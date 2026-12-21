import Foundation
import IntakePersistence

public struct ProviderObject: Sendable, Equatable {
    public enum Role: Sendable { case receipt, ciphertext }
    public let role: Role
    public let namespace, path, id, revision, contentHash: String
    public let size: Int

    public init(_ role: Role, namespace: String, path: String, id: String, revision: String,
                contentHash: String, size: Int) {
        self.role = role
        self.namespace = namespace
        self.path = path
        self.id = id
        self.revision = revision
        self.contentHash = contentHash
        self.size = size
    }

    func check(_ expected: Role, against observed: Self) throws {
        guard role == expected, observed == self,
              [namespace, path, id, revision].allSatisfy({ !$0.isEmpty && !$0.utf8.contains(0) }),
              namespace.utf8.elementsEqual(observed.namespace.utf8), path.utf8.elementsEqual(observed.path.utf8),
              id.utf8.elementsEqual(observed.id.utf8), revision.utf8.elementsEqual(observed.revision.utf8)
        else { throw VerificationError.binding }
    }
}

/// Independently authenticated commitments, including the final provider metadata for both roles.
public struct Commitment: Sendable, Equatable {
    public let project: Project
    public let submission: UUID
    public let revision: Int64
    public let caseID, artifact, key, filename, receiptHash, ciphertextHash: String
    public let receipt, ciphertext: ProviderObject

    public init(project: Project, submission: UUID, revision: Int64, caseID: String, artifact: String,
                key: String, filename: String, receiptHash: String, ciphertextHash: String,
                receipt: ProviderObject, ciphertext: ProviderObject) {
        self.project = project
        self.submission = submission
        self.revision = revision
        self.caseID = caseID
        self.artifact = artifact
        self.key = key
        self.filename = filename
        self.receiptHash = receiptHash
        self.ciphertextHash = ciphertextHash
        self.receipt = receipt
        self.ciphertext = ciphertext
    }
}

/// Supply only fresh authenticated and committed pairs in one configured issuer and namespace.
/// Check declaration digest, monotonic completion, current revisions, and key approval at every lookup.
public protocol Authority: Sendable {
    func current(_ item: Declaration) -> Commitment?
}

public struct Evidence: Sendable {
    let item: Declaration
    let raw: Data
    let receipt, ciphertext: ProviderObject

    public init(item: Declaration, raw: Data, receipt: ProviderObject, ciphertext: ProviderObject) throws {
        guard raw.count <= 16384 else { throw VerificationError.limit }
        self.item = item
        self.raw = raw
        self.receipt = receipt
        self.ciphertext = ciphertext
    }
}

/// Evidence of delivery consistency for one revision. Never authenticates the producer.
public struct TransportCheck: Sendable {
    public let commitment: Commitment
    fileprivate let evidence: Evidence
    fileprivate let owner: UUID
}

/// Authenticated decryption and receipt agreement only. Without inspection there is no inventory.
/// Even an inspected archive remains untrusted and grants no external file access.
public struct ArchiveCheck: Sendable {
    public let transport: TransportCheck
    public let size: Int
    public let sha256: String
    public let inspection: InspectionReport?
    fileprivate init(_ check: TransportCheck, _ receipt: Receipt, _ report: InspectionReport?) {
        inspection = report
        transport = check
        size = receipt.archiveSize
        sha256 = receipt.archiveHash
    }
}

public actor Verifier {
    private let coordinator: Coordinator
    private let authority: any Authority
    private let approved: [Project: Set<String>]
    private let owner = UUID()
    private var busy = false

    public init(coordinator: Coordinator, authority: any Authority, approved: [Project: Set<String>]) {
        self.coordinator = coordinator
        self.authority = authority
        self.approved = approved
    }

    private func current(_ evidence: Evidence) throws -> Commitment {
        let item = evidence.item
        guard let binding = authority.current(item) else { throw VerificationError.stale }
        let a = binding.receipt, b = binding.ciphertext
        try a.check(.receipt, against: evidence.receipt)
        try b.check(.ciphertext, against: evidence.ciphertext)
        // Swift String equality accepts canonical equivalents, including Kelvin sign for ASCII K.
        // Enforce the wire alphabet on every authority lookup, including approval rechecks.
        guard binding.caseID.utf8.allSatisfy({ $0 < 128 }), binding.filename.utf8.allSatisfy({ $0 < 128 }),
              binding.project == item.project, binding.submission == item.identity,
              binding.revision == item.revision, binding.artifact == item.artifact.hex,
              a.namespace.utf8.elementsEqual(b.namespace.utf8), a.path != b.path, a.id != b.id,
              a.size == evidence.raw.count, b.size == item.bytes, (1...item.project.encryptedLimit).contains(item.bytes)
        else { throw VerificationError.binding }
        guard approved[item.project]?.contains(binding.key) == true else { throw VerificationError.unapprovedKey }
        return binding
    }

    private func validate(_ evidence: Evidence, _ expected: Commitment,
                          consume: (Data) throws -> Void) async throws -> Receipt {
        let result = Fingerprint.calculate(evidence.raw)
        guard result.sha256 == expected.receiptHash else { throw VerificationError.receiptHash }
        guard result.dropbox == expected.receipt.contentHash else { throw VerificationError.providerHash }
        let parsed = try Receipt(evidence.raw, project: expected.project)
        guard parsed.caseID == expected.caseID, parsed.artifact == expected.artifact,
              parsed.key == expected.key, parsed.filename == expected.filename,
              parsed.encryptedHash == expected.ciphertextHash, parsed.encryptedSize == expected.ciphertext.size
        else { throw VerificationError.binding }
        let handle = try await coordinator.openDownloaded(evidence.item)
        defer { try? handle.close() }
        let file = try Fingerprint.read(handle, limit: parsed.encryptedSize, consume: consume)
        guard file.size == parsed.encryptedSize, file.sha256 == expected.ciphertextHash
        else { throw VerificationError.ciphertextHash }
        guard file.dropbox == expected.ciphertext.contentHash else { throw VerificationError.providerHash }
        return parsed
    }

    private func recheck(_ evidence: Evidence, _ expected: Commitment) async throws {
        try await coordinator.openDownloaded(evidence.item).close()
        try Task.checkCancellation()
        guard try current(evidence) == expected else { throw VerificationError.stale }
    }

    /// Runs without identity access as soon as both roles and a trusted completion are available.
    public func verify(_ evidence: Evidence) async throws -> TransportCheck {
        let binding = try current(evidence)
        _ = try await validate(evidence, binding) { _ in }
        try await recheck(evidence, binding)
        return TransportCheck(commitment: binding, evidence: evidence, owner: owner)
    }

    /// Fresh consent for this transport result. Only inspected previews may leave the reader.
    public func decrypt(_ check: TransportCheck, using age: Age, identities: any Identities,
                        inspect: Bool = false, approve: @Sendable (Commitment) async -> Bool) async throws -> ArchiveCheck {
        guard check.owner == owner, !busy else { throw VerificationError.denied }
        busy = true
        defer { busy = false }
        let binding = check.commitment, evidence = check.evidence
        try await recheck(evidence, binding)
        guard await approve(binding) else { throw VerificationError.denied }
        try await recheck(evidence, binding)
        do {
            return try await coordinator.withCiphertextSnapshot(for: evidence.item) { handle in
                try await self.authenticate(check, snapshot: SnapshotFile(handle), age: age,
                                            identities: identities, inspect: inspect)
            }
        } catch let failure as VerificationError where inspect && [
            .authentication, .archiveMismatch, .limit, .ciphertextHash
        ].contains(failure) {
            try await coordinator.quarantine(evidence.item)
            throw failure
        }
    }

    private func authenticate(_ check: TransportCheck, snapshot: SnapshotFile, age: Age,
                              identities: any Identities, inspect: Bool) async throws -> ArchiveCheck {
        let binding = check.commitment, evidence = check.evidence
        let receipt = try await validate(evidence, binding) { try snapshot.append($0) }
        try snapshot.finish()
        try await recheck(evidence, binding)
        let archive = try await age.authenticate(snapshot.handle, receipt: receipt, project: binding.project,
                                                 identities: identities, collect: inspect) {
            try await self.recheck(evidence, binding)
        }
        try await recheck(evidence, binding)
        guard inspect else { return ArchiveCheck(check, receipt, nil) }
        do {
            let report = try await Inspector.shared.inspect(archive, project: binding.project, receipt: receipt,
                                                            origin: .declared, duplicate: false, checks: .declared)
            try await recheck(evidence, binding)
            return ArchiveCheck(check, receipt, report)
        } catch let failure as InspectionFailure {
            try await coordinator.quarantine(evidence.item)
            throw failure
        }
    }
}

private extension UUID {
    var hex: String { uuidString.replacingOccurrences(of: "-", with: "").lowercased() }
}

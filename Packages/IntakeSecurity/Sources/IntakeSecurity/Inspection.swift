import CryptoKit
import Darwin
import Foundation
import IntakePersistence

public enum InspectionOrigin: String, Sendable {
    case legacy = "Manual import · Unencrypted legacy ZIP"
    case localPair = "Manual import · Encrypted pair"
    case dropbox = "Dropbox · Direct upload"
    case declared = "Independently declared upload"
}

public struct InventoryEntry: Identifiable, Sendable {
    public var id: String { path }
    public let path: String
    public let bytes: Int
    public let preview: String?
}

/// The caller supplies only checks completed before entering the archive reader.
/// A report exists only after structural inspection succeeds.
public enum InspectionChecks: String, Sendable {
    case structure = "Archive structure passed"
    case encrypted = "Hashes matched receipt · Decryption succeeded · Archive structure passed"
    case declared = "Transport checks passed · Hashes matched receipt · Decryption succeeded · Archive structure passed"
}

public struct InspectionReport: Sendable {
    public let project: String
    public private(set) var directBinding: String? = nil
    fileprivate mutating func bind(_ cipher: Data, _ receipt: Data) { directBinding = Fingerprint.calculate(cipher).sha256 + Fingerprint.calculate(receipt).sha256 }
    public let origin: InspectionOrigin
    public static let warning = "Untrusted diagnostic content. Support Inbox cannot confirm which software created this archive."
    public let checks: InspectionChecks
    public let quality: CollectionQuality
    public let warnings: Int
    public let fingerprint: String
    public let issueNumber: String?
    public let duplicate: Bool
    public let entries: [InventoryEntry]
}

actor Inspector {
    static let shared = Inspector()

    func inspect(_ data: Data, project: Project, receipt: Receipt?, origin: InspectionOrigin,
                 duplicate: Bool, checks: InspectionChecks = .structure) throws -> InspectionReport {
        try Task.checkCancellation()
        let pi = project == .wsprrypi
        guard data.count <= (pi ? 64 : 50) * ArchiveReader.mib else { throw InspectionFailure.limit }
        var archive = ArchiveReader(pi: pi)
        if pi { try archive.tar(data) } else { try archive.zip(data) }
        let (quality, warnings) = try archive.validate(project: project, receipt: receipt)
        let entries = archive.files.map {
            InventoryEntry(path: $0.key, bytes: $0.value.size, preview: $0.value.preview)
        }.sorted { $0.path < $1.path }
        try archive.checkpoint()
        return InspectionReport(project: pi ? "WsprryPi" : "QRSSMac", origin: origin, checks: checks, quality: quality,
                                warnings: warnings, fingerprint: SHA256.hash(data: data).hex,
                                issueNumber: pi ? receipt?.issue?.split(separator: "/").last.map(String.init) : nil,
                                duplicate: duplicate, entries: entries)
    }
}

public enum ImportFailure: Error, Sendable {
    case quarantined(InspectionFailure)
    case alreadyBlocked
    case busy
}

/// A separate local store. A manual pair can never mint a TransportCheck.
public actor ManualInspection {
    private let root: URL
    private var store: Coordinator?
    private var busy = false

    public init(root: URL) { self.root = root }

    private func read(_ url: URL, maximum: Int) throws -> Data {
        guard url.isFileURL, !url.path.utf8.contains(0) else { throw InspectionFailure.source }
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw InspectionFailure.source }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var contents = Data()
        _ = try Fingerprint.read(handle, limit: maximum) { contents.append($0) }
        guard !contents.isEmpty else { throw InspectionFailure.source }
        return contents
    }

    public func legacyZIP(_ url: URL) async throws -> InspectionReport {
        guard !busy else { throw ImportFailure.busy }
        busy = true
        defer { busy = false }
        let bytes = try read(url, maximum: Int(Project.qrssmac.manualLimit))
        return try await review(bytes, project: .qrssmac, receipt: nil, origin: .legacy, decrypt: nil)
    }

    /// A flat Dropbox pair has an issue or invitation binding but no authenticated declaration.
    public func direct(_ selected: Data, receipt bytes: Data, issue: String?, approvedKeys: Set<String>,
                       age: Age, identities: any Identities,
                       approve: @Sendable (String, String) async -> Bool) async throws -> InspectionReport {
        guard !busy else { throw ImportFailure.busy }
        busy = true
        defer { busy = false }
        guard bytes.count <= 16384, selected.count <= Project.wsprrypi.encryptedLimit else {
            throw VerificationError.binding
        }
        let parsed = try Receipt(bytes, project: .wsprrypi)
        guard parsed.issue == issue.map({ "https://github.com/WsprryPi/WsprryPi/issues/" + $0 }) else {
            throw VerificationError.binding
        }
        guard approvedKeys.contains(parsed.key) else { throw VerificationError.unapprovedKey }
        var report = try await inspectPair(selected, bytes, parsed, .wsprrypi, .dropbox, age, identities, approve)
        report.bind(selected, bytes)
        return report
    }

    public func encrypted(_ url: URL, receipt: URL, wsprrypi: Bool, approvedKeys: Set<String>,
                          age: Age, identities: any Identities,
                          approve: @Sendable (String, String) async -> Bool) async throws -> InspectionReport {
        guard !busy else { throw ImportFailure.busy }
        busy = true
        defer { busy = false }
        let project: Project = wsprrypi ? .wsprrypi : .qrssmac
        let bytes = try read(receipt, maximum: 16384)
        let parsed = try Receipt(bytes, project: project)
        guard approvedKeys.contains(parsed.key) else { throw VerificationError.unapprovedKey }
        var names = [parsed.filename + ".receipt.json"]
        if wsprrypi { names.append(String(parsed.filename.dropLast(".tar.gz.age".count)) + ".receipt.json") }
        guard parsed.encryptedSize <= project.manualLimit,
              url.lastPathComponent.utf8.elementsEqual(parsed.filename.utf8),
              names.contains(where: { receipt.lastPathComponent.utf8.elementsEqual($0.utf8) })
        else { throw VerificationError.binding }
        let selected = try read(url, maximum: parsed.encryptedSize)
        return try await inspectPair(selected, bytes, parsed, project, .localPair, age, identities, approve)
    }

    private func inspectPair(_ selected: Data, _ bytes: Data, _ parsed: Receipt, _ project: Project,
                             _ origin: InspectionOrigin,
                             _ age: Age, _ identities: any Identities,
                             _ approve: @Sendable (String, String) async -> Bool) async throws -> InspectionReport {
        guard selected.count == parsed.encryptedSize, SHA256.hash(data: selected).hex == parsed.encryptedHash
        else { throw VerificationError.ciphertextHash }
        guard await approve(parsed.caseID, parsed.key) else { throw VerificationError.denied }
        return try await review(selected, project: project, receipt: bytes, origin: origin, decrypt: (parsed, age, identities))
    }

    private func review(_ data: Data, project: Project, receipt: Data?, origin: InspectionOrigin,
                        decrypt: (Receipt, Age, any Identities)?) async throws -> InspectionReport {
        try Task.checkCancellation()
        let digest = SHA256.hash(data: data)
        // The two UUID columns hold all 256 bits. Bind manual ciphertext to its exact receipt.
        var index = SHA256()
        index.update(data: Data(digest))
        if let receipt { index.update(data: receipt) }
        let key = Data(index.finalize())
        let item = Declaration(project: project, identity: key.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) },
                               revision: 1, artifact: key.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(fromByteOffset: 16, as: uuid_t.self)) },
                               bytes: Int64(data.count))
        let coordinator = try store ?? Coordinator(root: root)
        store = coordinator
        let id = try await coordinator.admitManual(item)
        let state = try await coordinator.snapshot(id)
        guard state.disposition == "open" else { throw ImportFailure.alreadyBlocked }
        let duplicate = state.job == "done"
        if !duplicate {
            let lease = try await coordinator.claim(id)
            do { try await coordinator.finish(lease, data: data) }
            catch { try await coordinator.fail(lease); throw error }
        }
        do {
            let handle = try await coordinator.openDownloaded(item)
            defer { try? handle.close() }
            guard try Fingerprint.read(handle, limit: data.count).sha256 == digest.hex else {
                throw InspectionFailure.correlation
            }
            if let (parsed, age, identities) = decrypt {
                return try await coordinator.withCiphertextSnapshot(for: item) { scratch in
                    let snapshot = SnapshotFile(scratch)
                    try snapshot.append(data)
                    try snapshot.finish()
                    let plain = try await age.authenticate(scratch, receipt: parsed, project: project,
                                                           identities: identities, collect: true) {
                        try Task.checkCancellation()
                    }
                    return try await Inspector.shared.inspect(plain, project: project, receipt: parsed,
                                                              origin: origin, duplicate: duplicate, checks: .encrypted)
                }
            }
            return try await Inspector.shared.inspect(data, project: project, receipt: nil,
                                                      origin: origin, duplicate: duplicate)
        } catch let failure as InspectionFailure {
            try await coordinator.quarantine(item)
            throw ImportFailure.quarantined(failure)
        } catch let failure as VerificationError where [.authentication, .archiveMismatch, .limit].contains(failure) {
            try await coordinator.quarantine(item)
            throw ImportFailure.quarantined(.correlation)
        }
    }
}

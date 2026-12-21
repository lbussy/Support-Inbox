import CryptoKit
import Darwin
import Foundation
import IntakePersistence
import IntakeSecurity

public enum ActionBlock: Error, Sendable {
    case unavailable, pending, provenance, localFiles, authorization, age, mismatch, decision, unknown

    public var message: String {
        switch self {
        case .unavailable: "Submission unavailable. Select the current record again."
        case .pending: "An operation needs reconciliation. Keep both local files."
        case .provenance: "Choose the synced Incoming folder for this account again."
        case .localFiles: "Check the current pair and make both originals available offline in Dropbox."
        case .authorization: "Connect the separate cleanup grant in Accounts."
        case .age: "A matching grant at least 60 minutes old is required. Check grant history and the Mac clock."
        case .mismatch: "Dropbox changed or could not be verified. Check the inbox again."
        case .decision: "Archive both downloads, release holds, then resolve after inspection or explicitly reject."
        case .unknown: "Original absent or replaced. Removal is unconfirmed. No credit or retry."
        }
    }
}

public struct SubmissionLinkToken: Sendable, Equatable {
    static let prefix = "support-inbox://submission/"
    public let text: String

    public init?(_ text: String) {
        guard text.utf8.count == Self.prefix.utf8.count + 64, text.hasPrefix(Self.prefix),
              text.utf8.dropFirst(Self.prefix.utf8.count).allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
        else { return nil }
        self.text = text
    }
}

extension MaintenanceReport {
    public func link(for id: UUID) throws -> SubmissionLinkToken {
        let matches = rows.filter { $0.id == id }
        guard matches.count == 1, let row = matches.first else { throw ActionBlock.unavailable }
        return try token(for: row)
    }

    private func token(for row: ReviewRow) throws -> SubmissionLinkToken {
        let id = row.id
        guard row.complete, row.members.count == 2,
              row.members[0].id != row.members[1].id else { throw ActionBlock.unavailable }
        // The local random pair handle supplies entropy. Scope and immutable entries
        // prevent a restored lookalike from inheriting the old locator.
        var fields = ["submission-v1", namespace, id.uuidString]
        for entry in row.members {
            guard let object = entry.id, let revision = entry.revision, let hash = entry.hash, let size = entry.size,
                  directStem(entry.path, root: "/Incoming", project: .wsprrypi) == row.candidate.stem
            else { throw ActionBlock.unavailable }
            fields += [object, revision, hash, String(size), entry.path]
        }
        let digest = SHA256.hash(data: try JSONEncoder().encode(fields)).map { String(format: "%02x", $0) }.joined()
        guard let token = SubmissionLinkToken(SubmissionLinkToken.prefix + digest) else { throw ActionBlock.unavailable }
        return token
    }

    public func resolve(_ token: SubmissionLinkToken) throws -> UUID {
        let found = rows.filter { $0.complete && (try? self.token(for: $0)) == token }
        guard found.count == 1, let id = found.first?.id, try link(for: id) == token else { throw ActionBlock.unavailable }
        return id
    }
}

struct FileIdentity: Equatable, Codable, Sendable {
    let device: dev_t
    let inode: ino_t
    let changed: Int
    let fraction: Int
    init(_ info: stat) {
        device = info.st_dev
        inode = info.st_ino
        changed = info.st_ctimespec.tv_sec
        fraction = info.st_ctimespec.tv_nsec
    }
}

public struct SyncFolder: Codable, Sendable, Equatable {
    let namespace: String
    let path: String
    let identity: FileIdentity

    public init(_ folder: URL, namespace: String) throws {
        guard folder.isFileURL, folder.lastPathComponent == "Incoming", folder.path.hasPrefix("/"),
              !folder.pathComponents.contains(".."), !folder.pathComponents.contains("."), !folder.path.utf8.contains(0)
        else { throw ActionBlock.localFiles }
        self.namespace = namespace
        path = folder.path
        identity = try Self.directory(path)
    }

    static func directory(_ path: String) throws -> FileIdentity {
        let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard fd >= 0 else { throw ActionBlock.localFiles }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_flags & UInt32(SF_DATALESS) == 0 else { throw ActionBlock.localFiles }
        return FileIdentity(info)
    }

    func check() throws {
        let now = try Self.directory(path)
        guard now.device == identity.device, now.inode == identity.inode else { throw ActionBlock.localFiles }
    }
}

// The operator chooses the synced directory. Identity and hashes guard the handoff.
struct ChosenFolder: SyncProvenance {
    func verify(_ folder: SyncFolder, scope: String, members: [Entry]) throws {
        guard folder.namespace == scope, URL(fileURLWithPath: folder.path).lastPathComponent == "Incoming",
              members.count == 2, members[0].id != members[1].id else { throw ActionBlock.provenance }
        try folder.check()
    }
}

protocol SyncProvenance: Sendable {
    func verify(_ folder: SyncFolder, scope: String, members: [Entry]) throws
}

struct FinderSelection: Sendable {
    let folder: SyncFolder
    let files: [URL]
    let identities: [FileIdentity]

    static func inspect(_ folder: SyncFolder, row: ReviewRow, scope: String,
                        proof: any SyncProvenance) throws -> Self {
        guard folder.namespace == scope, row.complete, row.current, row.check != .quarantine else { throw ActionBlock.localFiles }
        try folder.check()
        try proof.verify(folder, scope: scope, members: row.members)
        let root = URL(fileURLWithPath: folder.path, isDirectory: true)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        var files = [URL](), identities = [FileIdentity]()
        for member in row.members {
            guard directStem(member.path, root: "/Incoming", project: .wsprrypi) == row.candidate.stem,
                  let size = member.size, size > 0, size <= Project.wsprrypi.encryptedLimit else { throw ActionBlock.localFiles }
            let name = String(member.path.dropFirst("/Incoming/".count))
            let matches = names.filter { $0.caseInsensitiveCompare(name) == .orderedSame }
            guard matches.count == 1, matches[0].utf8.elementsEqual(name.utf8) else { throw ActionBlock.localFiles }
            let url = root.appendingPathComponent(name)
            let expected = try identity(url)
            let fd = open(url.path, O_RDONLY | O_NOFOLLOW_ANY | O_NONBLOCK | O_CLOEXEC)
            guard fd >= 0 else { throw ActionBlock.localFiles }
            let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            defer { try? handle.close() }
            var info = stat()
            guard fstat(fd, &info) == 0, FileIdentity(info) == expected, info.st_size == size,
                  let data = try handle.read(upToCount: size + 1), data.count == size,
                  Fingerprint.calculate(data).dropbox == member.hash else { throw ActionBlock.localFiles }
            identities.append(expected)
            files.append(url)
        }
        return Self(folder: folder, files: files, identities: identities)
    }

    static func identity(_ url: URL) throws -> FileIdentity {
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1,
              info.st_flags & UInt32(SF_DATALESS) == 0,
              try url.resourceValues(forKeys: [.isAliasFileKey]).isAliasFile == false else { throw ActionBlock.localFiles }
        return FileIdentity(info)
    }

    func recheck() throws {
        try folder.check()
        guard try files.map(Self.identity) == identities else { throw ActionBlock.localFiles }
    }
}

@MainActor public final class SubmissionActions {
    let source: Discovery
    let proof: (any SyncProvenance)?
    let authority: (any RemovalAuthority)?
    public private(set) var intendedMembers = [String]()
    private var attempt = UUID()
    private var dispatchEpoch: UUID?
    private var approval: (Cleanup, Plan)?

    init(source: Discovery, proof: (any SyncProvenance)? = nil, authority: (any RemovalAuthority)? = nil) {
        self.source = source
        self.proof = proof
        self.authority = authority
    }

    public func copy(_ id: UUID, report: MaintenanceReport, valid: () -> Bool,
                     write: (String) -> Bool) async throws {
        let link = try report.link(for: id)
        guard try await source.maintenance().matches(report), !Task.isCancelled, valid(), write(link.text)
        else { throw ActionBlock.unavailable }
    }

    public func reveal(_ id: UUID, report: MaintenanceReport, folder: SyncFolder?,
                       valid: () -> Bool, select: ([URL]) -> Void) async throws {
        guard report.completeScan, let row = report.rows.first(where: { $0.id == id }),
              row.complete, row.current, row.check != .quarantine, let folder else { throw ActionBlock.localFiles }
        guard !report.rows.contains(where: { $0.id != id && $0.check == .quarantine && $0.overlaps(row) })
        else { throw ActionBlock.localFiles }
        guard let proof else { throw ActionBlock.provenance }
        let store = await source.actionStore()
        guard try await !store.hasConflictingOperation(for: row, includingSelf: true) else { throw ActionBlock.pending }
        let selection = try await Task.detached {
            try FinderSelection.inspect(folder, row: row, scope: report.namespace, proof: proof)
        }.value
        guard try await !store.hasConflictingOperation(for: row, includingSelf: true) else { throw ActionBlock.pending }
        let latest = try await source.maintenance()
        guard latest.matches(report), latest.completeScan, !Task.isCancelled, valid() else { throw ActionBlock.unavailable }
        try proof.verify(folder, scope: report.namespace, members: row.members)
        try selection.recheck()
        select(selection.files)
    }

    public func preview(_ id: UUID, report: MaintenanceReport) async throws -> Int {
        cancel()
        let ticket = attempt
        guard let row = report.rows.first(where: { $0.id == id }), row.complete else { throw ActionBlock.unavailable }
        let store = await source.actionStore()
        guard try await !store.hasConflictingOperation(for: row) else { throw ActionBlock.pending }
        let journal = try await store.operation(id)
        if !journal.isEmpty, try JSONDecoder().decode(Journal.self, from: journal).open { throw ActionBlock.pending }
        guard report.completeScan else { throw ActionBlock.mismatch }
        guard row.archived, !row.held, row.check != .quarantine,
              row.decision == .rejected || (row.decision == .resolved && row.check == .passed)
        else { throw ActionBlock.decision }
        let engine = authority.map { Cleanup($0, source, store, id) }
        if let engine {
            let plan = try await engine.preview()
            guard ticket == attempt, !Task.isCancelled, plan.revision == report.revision, plan.generation == report.generation,
                  plan.scope == report.namespace, plan.row == row else { throw ActionBlock.unavailable }
            intendedMembers = Array(row.details.suffix(plan.targets.count))
            approval = (engine, plan)
            return plan.proposed
        }
        throw ActionBlock.authorization
    }

    public func reconcile(_ id: UUID) async throws -> String {
        guard let authority else { throw ActionBlock.authorization }
        let engine = Cleanup(authority, source, await source.actionStore(), id)
        try await engine.reconcile()
        if engine.log.open { throw ActionBlock.unknown }
        if engine.log.attempts.isEmpty { return "No previous operation." }
        return "Confirmed removed: \(engine.log.credit) bytes. Still charged: \(engine.log.liability) bytes. No request resent."
    }

    public func cancel() {
        if let epoch = approval?.1.epoch ?? dispatchEpoch, authority?.epoch == epoch {
            authority?.epoch = UUID()
        }
        attempt = UUID()
        approval = nil
        intendedMembers = []
    }

    public func confirm(_ id: UUID) async throws {
        guard let (engine, plan) = approval, plan.row.id == id else { throw ActionBlock.unavailable }
        approval = nil
        dispatchEpoch = plan.epoch
        defer { dispatchEpoch = nil }
        try await engine.confirm(plan)
        guard !engine.log.open, engine.log.confirmed == plan.original else { throw ActionBlock.pending }
    }
}

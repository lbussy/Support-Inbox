import CryptoKit
import Darwin
import Foundation
import IntakePersistence
import IntakeSecurity

public enum ActionBlock: Error, Sendable {
    case unavailable, provenance, localFiles, partial

    public var message: String {
        switch self {
        case .unavailable: "Submission changed. Select it again."
        case .provenance: "Choose the incoming folder in Projects."
        case .localFiles: "Check permissions and make both matching originals available offline in Incoming."
        case .partial: "The receipt moved to Trash. The encrypted bundle was not confirmed moved. Check Incoming and Trash before continuing."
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

extension MaintenanceReport {
    func matches(_ other: MaintenanceReport) -> Bool {
        namespace == other.namespace && generation == other.generation && revision == other.revision && before == other.before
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

    public var location: URL { URL(fileURLWithPath: path, isDirectory: true) }
    public var accessible: Bool { (try? check()) != nil }
    public func belongs(to namespace: String) -> Bool { self.namespace == namespace }

    public init(_ folder: URL, namespace: String) throws {
        guard folder.isFileURL, folder.path != "/", folder.path.hasPrefix("/"),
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
        guard path.hasPrefix("/"), path != "/", !path.utf8.contains(0),
              !location.pathComponents.contains(".."), !location.pathComponents.contains(".") else { throw ActionBlock.localFiles }
        let now = try Self.directory(path)
        guard now.device == identity.device, now.inode == identity.inode else { throw ActionBlock.localFiles }
    }
}

// The operator chooses the synced directory. Identity and hashes guard the handoff.
struct ChosenFolder: SyncProvenance {
    func verify(_ folder: SyncFolder, scope: String, members: [Entry]) throws {
        guard folder.namespace == scope, folder.path != "/",
              members.count == 2, members[0].id != members[1].id else { throw ActionBlock.provenance }
        try folder.check()
    }
}

protocol SyncProvenance: Sendable {
    func verify(_ folder: SyncFolder, scope: String, members: [Entry]) throws
}

// Avoid repeatedly hashing an unchanged, mismatched pair while the selection stays open.
public struct LocalFileProbe {
    private var previous: [FileIdentity] = []
    private var retry = ContinuousClock.now
    private var revision: UUID?
    private var target: UUID?
    public init() {}

    public mutating func needsCheck(_ id: UUID, report: MaintenanceReport, folder: SyncFolder) -> Bool {
        guard let row = report.rows.first(where: { $0.id == id }), row.current, row.complete,
              folder.namespace == report.namespace, let directory = try? SyncFolder.directory(folder.path),
              directory.device == folder.identity.device, directory.inode == folder.identity.inode
        else { previous = []; return false }
        var stamp = [directory]
        for entry in row.members {
            guard directStem(entry.path, root: "/Incoming", project: .wsprrypi) == row.candidate.stem,
                  let identity = try? FinderSelection.identity(URL(fileURLWithPath: folder.path)
                    .appendingPathComponent(String(entry.path.dropFirst("/Incoming/".count))))
            else { previous = []; return false }
            stamp.append(identity)
        }
        guard stamp != previous || revision != report.revision || target != id || .now >= retry else { return false }
        retry = .now + .seconds(30)
        previous = stamp
        revision = report.revision
        target = id
        return true
    }
}

public struct FinderSelection: Sendable, Equatable {
    public let id: UUID
    public var names: [String] { files.map(\.lastPathComponent) }

    public func available(in choice: SyncFolder?, for target: UUID?) -> Bool {
        guard choice == folder, id == target else { return false }
        return (try? recheck()) != nil
    }

    public var canTrash: Bool {
        guard access(folder.path, W_OK | X_OK) == 0 else { return false }
        return files.allSatisfy { url in
            var info = stat()
            return lstat(url.path, &info) == 0 &&
                info.st_flags & UInt32(UF_IMMUTABLE | SF_IMMUTABLE | UF_APPEND | SF_APPEND) == 0 &&
                FileManager.default.isDeletableFile(atPath: url.path)
        }
    }

    public func moveToTrash() throws {
        try move { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    }

    func move(_ trash: (URL) throws -> Void) throws {
        try recheck()
        guard canTrash else { throw ActionBlock.localFiles }
        for (index, url) in files.enumerated() {
            do {
                try folder.check()
                guard try Self.identity(url) == identities[index] else { throw ActionBlock.localFiles }
                try trash(url)
            } catch {
                throw index == 0 ? ActionBlock.localFiles : ActionBlock.partial
            }
        }
    }

    let folder: SyncFolder
    let files: [URL]
    let identities: [FileIdentity]

    static func inspect(_ folder: SyncFolder, row: ReviewRow, scope: String,
                        proof: any SyncProvenance) throws -> Self {
        guard folder.namespace == scope, row.complete, row.current else { throw ActionBlock.localFiles }
        try folder.check()
        try proof.verify(folder, scope: scope, members: row.members)
        let root = URL(fileURLWithPath: folder.path, isDirectory: true)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        guard row.members.count == 2, row.members[0].path != row.members[1].path else { throw ActionBlock.localFiles }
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
        return Self(id: row.id, folder: folder, files: files, identities: identities)
    }

    static func identity(_ url: URL) throws -> FileIdentity {
        var info = stat()
        guard lstat(url.path, &info) == 0, access(url.path, R_OK) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1,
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
    init(source: Discovery, proof: (any SyncProvenance)? = nil) {
        self.source = source
        self.proof = proof
    }

    public func copy(_ id: UUID, report: MaintenanceReport, folder: SyncFolder?,
                     valid: () -> Bool, write: (String) -> Bool) async throws {
        let selection = try await localSelection(id, report: report, folder: folder)
        let encrypted = selection.files.filter { $0.lastPathComponent.hasSuffix(".tar.gz.age") }
        guard encrypted.count == 1, let original = encrypted.first, original.isFileURL, valid()
        else { throw ActionBlock.unavailable }
        try selection.recheck()
        guard write(original.absoluteString) else { throw ActionBlock.unavailable }
    }

    public func reveal(_ id: UUID, report: MaintenanceReport, folder: SyncFolder?,
                       valid: () -> Bool, select: ([URL]) -> Void) async throws {
        let selection = try await localSelection(id, report: report, folder: folder)
        guard valid() else { throw ActionBlock.unavailable }
        try selection.recheck()
        select(selection.files)
    }

    public func localSelection(_ id: UUID, report: MaintenanceReport, folder: SyncFolder?) async throws -> FinderSelection {
        guard let row = report.rows.first(where: { $0.id == id }), let folder, let proof
        else { throw ActionBlock.provenance }
        let selection = try await Task.detached {
            try FinderSelection.inspect(folder, row: row, scope: report.namespace, proof: proof)
        }.value
        guard try await source.maintenance().matches(report), !Task.isCancelled else { throw ActionBlock.unavailable }
        try selection.recheck()
        return selection
    }
}

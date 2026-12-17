import Foundation
import CryptoKit
import IntakePersistence
import IntakeSecurity

public enum SyncError: Error, Equatable {
    case folderIdentity, localInventory, authorization, offline, reset, missing, changed, invalid, limit, busy, throttled, storage
}

public enum SyncStatus: Equatable, Sendable {
    case idle, checking, more, offline, authorization, missing, retry, review
    case current(downloaded: Int, unmatched: Int)
}

struct Entry: Codable, Equatable, Sendable {
    let tag, path: String
    var id, revision, hash: String?
    var size: Int?
    enum CodingKeys: String, CodingKey {
        case tag = ".tag", path = "path_display", id, revision = "rev", hash = "content_hash", size
    }

    func object(_ role: ProviderObject.Role, namespace: String, maximum: Int64) throws -> ProviderObject {
        guard tag == "file", let id, id.hasPrefix("id:"), id.count > 3, id.wire(256),
              let revision, revision.wire(128), let hash, hash.utf8.count == 64,
              hash.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              let size, size > 0, size <= maximum else { throw SyncError.invalid }
        return ProviderObject(role, namespace: namespace, path: path, id: id,
                              revision: revision, contentHash: hash, size: size)
    }
}

extension String {
    func wire(_ limit: Int) -> Bool {
        !isEmpty && utf8.count <= limit && utf8.allSatisfy { (33...126).contains($0) }
    }
}

struct Page: Codable, Sendable {
    let entries: [Entry]
    let cursor: String
    let has_more: Bool
}

// Direct WsprryPi uploads use an issue number or the anonymous marker and an issuer-generated UUID.
// Neither component is the artifact identifier inside the receipt.
func directStem(_ path: String, root: String, project: Project) -> String? {
    let prefix = root + "/"
    guard project == .wsprrypi, path.hasPrefix(prefix), path.utf8.count <= 128 else { return nil }
    let name = String(path.dropFirst(prefix.count))
    guard let suffix = [".tar.gz.age", ".receipt.json"].first(where: { name.hasSuffix($0) }) else { return nil }
    let stem = String(name.dropLast(suffix.count))
    let fields = stem.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
    guard fields.count == 2 else { return nil }
    let issue = (1...10).contains(fields[0].count) && fields[0].first != "0" &&
        fields[0].utf8.allSatisfy { (48...57).contains($0) }
    guard issue || fields[0] == "anonymous",
          let uuid = UUID(uuidString: String(fields[1])),
          fields[1] == uuid.uuidString.lowercased() else { return nil }
    return stem
}

/// Trusted local configuration, never inferred from an API path or receipt.
struct ReaderBinding: Sendable {
    let project: Project
    let environment: IntakeEnvironment
    let namespace: String
    let client, account, folderID: String

    init(project: Project, environment: IntakeEnvironment, client: String, account: String, folderID: String) throws {
        guard client.wire(128), account.wire(128), folderID.wire(256) else { throw SyncError.invalid }
        self.folderID = folderID
        self.client = client
        self.account = account
        self.project = project
        self.environment = environment
        let fields = ["app-folder-v2", project.rawValue, environment.rawValue, client, account, folderID]
        let bytes = Data(fields.joined(separator: "\0").utf8)
        namespace = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    func accepts(_ object: ProviderObject) -> Bool {
        guard object.namespace == namespace else { return false }
        if directStem(object.path, root: environment.root, project: project) != nil {
            return object.path.hasSuffix(object.role == .receipt ? ".receipt.json" : ".tar.gz.age")
        }
        let root = environment.root + "/"
        guard object.path.hasPrefix(root) else { return false }
        let parts = object.path.dropFirst(root.count).split(separator: "/", omittingEmptySubsequences: false)
        return parts.count == 2 && parts[0].count == 32 &&
            parts[0].allSatisfy { $0.isASCII && $0.isHexDigit && !$0.isUppercase } &&
            parts[1].hasPrefix(project.rawValue + "-support-")
    }
}

protocol Provider: Sendable {
    var binding: ReaderBinding { get }
    func page(root: String, cursor: String?) async throws -> Page
    func download(_ object: ProviderObject) async throws -> Data
}

enum IntakeEnvironment: String, Sendable {
    case intake, qualification

    var root: String {
        self == .qualification ? "/_Qualification/Incoming" : "/Incoming"
    }
}

// The app always injects this offline provider. These bytes exercise transport only.
struct SampleProvider: Provider {
    let binding: ReaderBinding

    init(_ project: Project) throws {
        binding = try ReaderBinding(project: project, environment: .intake, client: "sample-" + project.rawValue,
                                    account: "offline", folderID: "sample-folder-" + project.rawValue)
    }
    static let folder = String(repeating: "1", count: 32)
    static func bytes(_ path: String) -> Data { Data(("Synthetic " + path).utf8) }

    static func sample(_ project: Project, receipt: Bool) -> Entry {
        let name = project.rawValue + "-support-0000-0000-0000-" + String(repeating: "2", count: 32)
        let path = IntakeEnvironment.intake.root + "/" + folder + "/" + name + "." + project.archive + ".age" +
            (receipt ? ".receipt.json" : "")
        let content = bytes(path)
        return Entry(tag: "file", path: path, id: "id:" + project.rawValue + (receipt ? "r" : "c"),
                     revision: "a1", hash: Fingerprint.calculate(content).dropbox, size: content.count)
    }

    func page(root: String, cursor: String?) async throws -> Page {
        let project = binding.project
        guard root == IntakeEnvironment.intake.root else { throw SyncError.missing }
        let entries = project == .qrssmac ? [Self.sample(project, receipt: true)] :
            [Self.sample(project, receipt: true), Self.sample(project, receipt: false)]
        return Page(entries: cursor == nil ? entries : [], cursor: "sample-v1", has_more: false)
    }

    func download(_ object: ProviderObject) async throws -> Data {
        guard binding.accepts(object) else { throw SyncError.invalid }
        return Self.bytes(object.path)
    }
}

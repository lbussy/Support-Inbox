import Foundation
import IntakePersistence
import IntakeSecurity

public enum SyncError: Error, Equatable {
    case authorization, offline, reset, missing, changed, invalid, limit, busy, throttled, storage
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

protocol Provider: Sendable {
    var namespace: String { get }
    func page(root: String, cursor: String?) async throws -> Page
    func download(_ object: ProviderObject) async throws -> Data
}

enum IntakeEnvironment: String, Sendable {
    case intake, qualification

    func folder(_ project: Project) -> String {
        let prefix = self == .qualification ? "_Qualification/" : ""
        let name = project == .wsprrypi ? "WsprryPi" : "QRSSMac"
        return "/Support Bundle Intake/" + prefix + name + "/Incoming"
    }
}

extension Project {
    var folder: String { IntakeEnvironment.intake.folder(self) }
}

// The app always injects this offline provider. These bytes exercise transport only.
struct SampleProvider: Provider {
    let namespace = "local-simulation"
    static let folder = String(repeating: "1", count: 32)
    static func bytes(_ path: String) -> Data { Data(("Synthetic " + path).utf8) }

    static func sample(_ project: Project, receipt: Bool) -> Entry {
        let name = project.rawValue + "-support-0000-0000-0000-" + String(repeating: "2", count: 32)
        let path = project.folder + "/" + folder + "/" + name + "." + project.archive + ".age" +
            (receipt ? ".receipt.json" : "")
        let content = bytes(path)
        return Entry(tag: "file", path: path, id: "id:" + project.rawValue + (receipt ? "r" : "c"),
                     revision: "a1", hash: Fingerprint.calculate(content).dropbox, size: content.count)
    }

    func page(root: String, cursor: String?) async throws -> Page {
        guard let project = Project.allCases.first(where: { $0.folder == root }) else { throw SyncError.missing }
        let entries = project == .qrssmac ? [Self.sample(project, receipt: true)] :
            [Self.sample(project, receipt: true), Self.sample(project, receipt: false)]
        return Page(entries: cursor == nil ? entries : [], cursor: "sample-v1", has_more: false)
    }

    func download(_ object: ProviderObject) async throws -> Data { Self.bytes(object.path) }
}

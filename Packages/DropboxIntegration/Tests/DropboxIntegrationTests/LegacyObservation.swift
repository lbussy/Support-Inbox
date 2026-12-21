import Foundation
import IntakePersistence
@testable import DropboxIntegration

struct Observation {
    var files = [String: Entry]()
    private var paths = [String: String]()

    mutating func apply(_ entry: Entry) throws {
        let key = entry.path.lowercased()
        guard key.hasPrefix("/incoming/"), key.utf8.count <= 2048,
              !key.split(separator: "/").contains(where: { $0 == "." || $0 == ".." })
        else { throw SyncError.invalid }
        switch entry.tag {
        case "deleted", "folder":
            if let id = files.removeValue(forKey: key)?.id { paths[id] = nil }
            if entry.tag == "deleted" {
                for path in files.keys.filter({ $0.hasPrefix(key + "/") }) {
                    if let id = files.removeValue(forKey: path)?.id { paths[id] = nil }
                }
            }
        case "file":
            guard let id = entry.id, id.count > 3, id.hasPrefix("id:"), id.wire(256),
                  let rev = entry.revision, rev.wire(128), let size = entry.size, size >= 0
            else { throw SyncError.invalid }
            if let old = paths[id] {
                if files[old]?.revision == rev && files[old]?.size != size { throw SyncError.changed }
                files[old] = nil
            }
            if let prior = files[key]?.id { paths[prior] = nil }
            files[key] = entry
            paths[id] = key
            guard files.count <= 8192 else { throw SyncError.limit }
        default: throw SyncError.invalid
        }
    }

    func summary() throws -> StorageObservation {
        var bytes = 0, rejected = 0, unknown = 0
        var objects = [String: String]()
        for entry in files.values {
            guard let size = entry.size, size <= Int.max - bytes else { throw SyncError.limit }
            bytes += size
            guard let stem = directStem(entry.path, root: "/Incoming", project: .wsprrypi) else {
                unknown += 1
                continue
            }
            let receipt = entry.path.hasSuffix(".receipt.json")
            let max: Int64 = receipt ? 16384 : Project.wsprrypi.encryptedLimit
            let valid = (try? entry.object(receipt ? .receipt : .ciphertext, namespace: "", maximum: max)) != nil
            if !valid { rejected += 1 }
            let label = receipt ? "receipt" : "archive"
            objects[stem, default: ""] += (valid ? label : "rejected " + label) + " "
        }
        let partial = objects.values.filter { !$0.contains("receipt") || !$0.contains("archive") }.count
        return StorageObservation(bytes: bytes, rejected: rejected, unknown: unknown, partial: partial, objects: objects)
    }
}

public struct StorageObservation: Sendable {
    public let date = Date()
    public let bytes, rejected, unknown, partial: Int
    public let objects: [String: String]
}

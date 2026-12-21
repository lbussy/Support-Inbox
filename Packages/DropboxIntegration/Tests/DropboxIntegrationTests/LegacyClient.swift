import Foundation
import CryptoKit
import Security
import IntakeSecurity
import IntakePersistence
@testable import DropboxIntegration

struct Client: Provider {
    let binding: ReaderBinding
    let oauth: OAuth
    let http: any HTTP

    init(binding: ReaderBinding, oauth: OAuth, http: any HTTP) throws {
        guard oauth.matches(binding) else { throw SyncError.authorization }
        self.binding = binding
        self.oauth = oauth
        self.http = http
    }

    private func call(_ route: String, body: Data, limit: Int) async throws -> Reply {
        let file = route == "download"
        let host = file ? "content.dropboxapi.com" : "api.dropboxapi.com"
        var request = URLRequest(url: URL(string: "https://" + host + "/2/files/" + route)!)
        request.httpMethod = "POST"
        if file {
            request.setValue(String(decoding: body, as: UTF8.self), forHTTPHeaderField: "Dropbox-API-Arg")
        } else {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        var token = try await oauth.bearer()
        for attempt in 0...1 {
            try Task.checkCancellation()
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
            let reply = try await http.send(request, limit: limit)
            switch reply.status {
            case 200:
                guard reply.body.count <= limit else { throw SyncError.limit }
                return reply
            case 401 where attempt == 0: token = try await oauth.bearer(rejected: token)
            case 401, 403:
                await oauth.denied(token)
                throw SyncError.authorization
            case 409:
                guard route.hasPrefix("list_folder") else { throw SyncError.changed }
                let body = try? JSONSerialization.jsonObject(with: reply.body) as? [String: Any]
                let error = body?["error"] as? [String: Any]
                if error?[".tag"] as? String == "reset" { throw SyncError.reset }
                if error?[".tag"] as? String == "path" { throw SyncError.missing }
                throw SyncError.invalid
            case 429: throw SyncError.throttled
            case 500...599: throw SyncError.offline
            default: throw SyncError.invalid
            }
        }
        throw SyncError.authorization
    }

    func verifyIncoming() async throws {
        guard binding.project == .wsprrypi, binding.environment == .intake else { throw SyncError.invalid }
        let body = try JSONEncoder().encode(["path": binding.environment.root])
        let reply = try await call("get_metadata", body: body, limit: 65536)
        let fields = try JSONSerialization.jsonObject(with: reply.body) as? [String: Any]
        guard fields?[".tag"] as? String == "folder",
              fields?["id"] as? String == binding.folderID,
              fields?["path_display"] as? String == binding.environment.root else { throw SyncError.folderIdentity }
    }

    func page(root: String, cursor: String?) async throws -> Page {
        guard root == binding.environment.root else { throw SyncError.invalid }
        let body: Data
        if let cursor {
            body = try JSONEncoder().encode(["cursor": cursor])
        } else {
            body = try JSONSerialization.data(withJSONObject: ["path": root, "recursive": true,
                "limit": 128, "include_deleted": true, "include_mounted_folders": false])
        }
        let reply = try await call(cursor == nil ? "list_folder" : "list_folder/continue",
                                   body: body, limit: 2 * 1024 * 1024)
        let page = try JSONDecoder().decode(Page.self, from: reply.body)
        // Recursive Dropbox listings include the selected folder itself. Only its
        // exact verified directory record is metadata rather than a child entry.
        guard page.entries.count <= 2048 else { throw SyncError.limit }
        var children = [Entry]()
        for entry in page.entries {
            if entry.path == root {
                guard entry.tag == "folder", entry.id == binding.folderID else { throw SyncError.folderIdentity }
            } else {
                children.append(entry)
            }
        }
        return Page(entries: children, cursor: page.cursor, has_more: page.has_more)
    }

    private func compare(_ data: Data, _ expected: ProviderObject, download: Bool = false) throws {
        guard data.count <= 65536 else { throw SyncError.limit }
        var metadata = data
        // Download returns FileMetadata directly, while get_metadata uses the tagged Metadata union.
        if download, var fields = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           fields[".tag"] == nil {
            fields[".tag"] = "file"
            metadata = try JSONSerialization.data(withJSONObject: fields)
        }
        guard let entry = try? JSONDecoder().decode(Entry.self, from: metadata),
              entry.path.utf8.elementsEqual(expected.path.utf8),
              try entry.object(expected.role, namespace: binding.namespace, maximum: Int64(expected.size)) == expected
        else { throw SyncError.changed }
    }

    func download(_ object: ProviderObject) async throws -> Data {
        guard binding.accepts(object) else { throw SyncError.invalid }
        let current = try JSONEncoder().encode(["path": object.id])
        let pinned = try JSONEncoder().encode(["path": "rev:" + object.revision])
        try compare(await call("get_metadata", body: current, limit: 65536).body, object)
        let reply = try await call("download", body: pinned, limit: object.size)
        guard let metadata = reply.result, reply.body.count == object.size else { throw SyncError.changed }
        try compare(Data(metadata.utf8), object, download: true)
        try compare(await call("get_metadata", body: current, limit: 65536).body, object)
        return reply.body
    }
}

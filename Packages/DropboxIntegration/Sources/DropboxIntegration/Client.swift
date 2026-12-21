import Foundation
import IntakeSecurity
import IntakePersistence

struct Reply: Sendable {
    let status: Int
    let body: Data
    var result: String?
}

protocol HTTP: Sendable {
    func send(_ request: URLRequest, limit: Int) async throws -> Reply
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

// Only the separately configured beta reader uses this transport. Samples stay offline.
struct HTTPS: HTTP {
    var invitations = false
    var cleanup = false
    func send(_ request: URLRequest, limit: Int) async throws -> Reply {
        guard let url = request.url, url.scheme == "https", request.httpMethod == "POST",
              url.port == nil, url.user == nil, url.password == nil, url.query == nil,
              url.fragment == nil,
              cleanup ? (!invitations && ["https://api.dropboxapi.com/oauth2/token",
                "https://api.dropboxapi.com/2/files/get_metadata",
                "https://api.dropboxapi.com/2/files/delete_v2"].contains(url.absoluteString)) :
              invitations ? (url.host == "support.wsprrypi.net" &&
                ["/v1/invitations/create", "/v1/invitations/status", "/v1/invitations/grants", "/v1/invitations/revoke"].contains(url.path)) :
              ((url.host == "api.dropboxapi.com" && ["/oauth2/token", "/2/files/list_folder",
                "/2/files/list_folder/continue", "/2/files/get_metadata"].contains(url.path)) ||
              (url.host == "content.dropboxapi.com" && url.path == "/2/files/download"))
        else { throw SyncError.invalid }
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 180
        let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse, response.url == url else { throw SyncError.invalid }
            let ceiling = [200, 201].contains(http.statusCode) ? limit : 16384
            guard response.expectedContentLength <= ceiling else { throw SyncError.limit }
            var data = Data()
            for try await byte in bytes {
                guard data.count < ceiling else { throw SyncError.limit }
                data.append(byte)
            }
            return Reply(status: http.statusCode, body: data, result: http.value(forHTTPHeaderField: "Dropbox-API-Result"))
        } catch let e as SyncError { throw e }
          catch { throw SyncError.offline }
    }
}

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

    /// Composition for a separately authorized read-only trial. Never selected by the sample app.
    static func development(clientID: String, accountID: String, project: Project,
                            environment: IntakeEnvironment, folderID: String) throws -> Client {
        let http = HTTPS()
        let binding = try ReaderBinding(project: project, environment: environment, client: clientID,
                                        account: accountID, folderID: folderID)
        let beta = project == .wsprrypi && environment == .intake
        let vault = Keychain(app: beta ? "beta.login.reader" : "app-folder-v2.reader",
                             account: binding.namespace, loginOnly: beta)
        let oauth = try OAuth(client: clientID, account: accountID, redirect: LoopbackCallback.redirect, secrets: vault, http: http)
        return try Client(binding: binding, oauth: oauth, http: http)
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

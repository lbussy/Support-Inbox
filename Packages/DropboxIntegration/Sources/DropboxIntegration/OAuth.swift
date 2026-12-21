import Foundation
import CryptoKit
import Security

protocol Secrets: Sendable {
    func read() throws -> String?
    func replace(_ token: String?) throws
}

struct Keychain: Secrets {
    let app: String
    let account: String
    var loginOnly: Bool = false

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "SupportInbox.development.dropbox." + app,
         kSecAttrAccount as String: account,
         kSecAttrSynchronizable as String: false,
         kSecUseDataProtectionKeychain as String: !loginOnly]
    }

    func read() throws -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data,
              let value = String(data: data, encoding: .utf8), value.wire(8192)
        else { throw SyncError.authorization }
        return value
    }

    func replace(_ token: String?) throws {
        let q = query as CFDictionary
        guard let token else {
            let result = SecItemDelete(q)
            guard result == errSecSuccess || result == errSecItemNotFound else { throw SyncError.storage }
            return
        }
        var values: [String: Any] = [kSecValueData as String: Data(token.utf8)]
        if !loginOnly {
            values[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        }
        var status = SecItemUpdate(q, values as CFDictionary)
        if status == errSecItemNotFound {
            if loginOnly {
                // The private Developer ID build uses a local ACL trusting only its signed creator.
                var trusted: SecTrustedApplication?
                var access: SecAccess?
                guard SecTrustedApplicationCreateFromPath(nil, &trusted) == errSecSuccess, let trusted,
                      SecAccessCreate("Support Inbox WsprryPi reader" as CFString, [trusted] as CFArray, &access) == errSecSuccess,
                      let access else { throw SyncError.storage }
                values[kSecAttrAccess as String] = access
            }
            status = SecItemAdd(query.merging(values) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw SyncError.storage }
    }
}

private extension Data {
    var url64: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}

actor OAuth {
    private struct Tokens: Decodable {
        let access_token: String
        let refresh_token, account_id, scope: String?
        let expires_in: Int
    }

    private let scopes: [String]
    nonisolated let cleanup: Bool
    private let client, account, redirect: String

    nonisolated func matches(_ binding: ReaderBinding) -> Bool {
        !cleanup && client == binding.client && account == binding.account
    }

    nonisolated func cleanupMatches(_ binding: ReaderBinding) -> Bool {
        cleanup && client == binding.client && account == binding.account
    }

    private let secrets: any Secrets
    private let http: any HTTP
    private var pending: (state: String, verifier: String, until: ContinuousClock.Instant)?
    private var cached: (value: String, until: ContinuousClock.Instant)?
    private var listener: Task<URL, Error>?
    private var exchanging = false
    private var requiresAuthorization = false

    init(client: String, account: String, redirect: URL, secrets: any Secrets, http: any HTTP, cleanup: Bool = false) throws {
        guard client.wire(128), account.wire(128), let scheme = redirect.scheme,
              !["file", "data"].contains(scheme.lowercased()),
              scheme.lowercased() != "http" || redirect.absoluteString == LoopbackCallback.redirect.absoluteString,
              redirect.host != nil,
              redirect.query == nil, redirect.fragment == nil, redirect.user == nil, redirect.password == nil
        else { throw SyncError.invalid }
        self.cleanup = cleanup
        scopes = [cleanup ? "files.content.write" : "files.content.read", "files.metadata.read"]
        self.client = client
        self.account = account
        self.redirect = redirect.absoluteString
        self.secrets = secrets
        self.http = http
    }

    private func random() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, 32, &bytes) == errSecSuccess else { throw SyncError.authorization }
        return Data(bytes).url64
    }

    private func form(_ fields: [String: String]) -> String {
        let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return fields.sorted { $0.key < $1.key }.map {
            $0.key + "=" + ($0.value.addingPercentEncoding(withAllowedCharacters: safe) ?? "")
        }.joined(separator: "&")
    }

    func begin() throws -> URL {
        // A loopback request may be presented only after both sockets are bound.
        guard redirect != LoopbackCallback.redirect.absoluteString else { throw SyncError.invalid }
        return try prepareRequest()
    }

    private func prepareRequest() throws -> URL {
        guard listener == nil, !exchanging else { throw SyncError.busy }
        let verifier = try random(), state = try random()
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).url64
        let query = form(["client_id": client, "response_type": "code", "token_access_type": "offline",
                          "redirect_uri": redirect, "state": state, "scope": scopes.joined(separator: " "),
                          "code_challenge": challenge, "code_challenge_method": "S256"])
        guard let url = URL(string: "https://www.dropbox.com/oauth2/authorize?" + query) else { throw SyncError.invalid }
        pending = (state, verifier, .now + .seconds(300))
        return url
    }

    /// Only an explicit authorization may present a URL. The sample app never invokes this.
    func authorizeLocally(present: @escaping @MainActor @Sendable (URL) throws -> Void) async throws {
        guard redirect == LoopbackCallback.redirect.absoluteString, pending == nil else { throw SyncError.busy }
        try Task.checkCancellation()
        let request = try prepareRequest()
        guard let attempt = pending else { throw SyncError.authorization }
        let task = Task {
            try await LoopbackCallback.receive(state: attempt.state, until: attempt.until) {
                try Task.checkCancellation()
                try present(request)
            }
        }
        listener = task
        defer {
            listener = nil
            if pending?.state == attempt.state { pending = nil }
        }
        let url = try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
        try Task.checkCancellation()
        guard pending?.state == attempt.state else { throw SyncError.authorization }
        try await finish(url)
    }

    func complete(_ callback: URL) async throws {
        guard listener == nil else { throw SyncError.busy }
        try await finish(callback)
    }

    private func finish(_ callback: URL) async throws {
        guard let attempt = pending, !exchanging else { throw SyncError.authorization }
        pending = nil
        guard attempt.until > .now, callback.absoluteString.utf8.count <= 8192,
              var c = URLComponents(url: callback, resolvingAgainstBaseURL: false),
              let items = c.queryItems else { throw SyncError.authorization }
        c.query = nil
        let codes = items.filter { $0.name == "code" }
        guard c.string?.utf8.elementsEqual(redirect.utf8) == true, items.count == 2,
              items.contains(URLQueryItem(name: "state", value: attempt.state)),
              codes.count == 1, let code = codes.first?.value, code.wire(4096)
        else { throw SyncError.authorization }
        _ = try await exchange(["grant_type": "authorization_code", "code": code,
                                "redirect_uri": redirect, "code_verifier": attempt.verifier], initial: true)
    }

    func bearer(rejected: String? = nil) async throws -> String {
        guard listener == nil, !exchanging else { throw SyncError.busy }
        guard !requiresAuthorization else { throw SyncError.authorization }
        if let cached, cached.value != rejected, cached.until > .now { return cached.value }
        cached = nil
        guard let refresh = try secrets.read(), refresh.wire(8192) else { throw SyncError.authorization }
        do {
            return try await exchange(["grant_type": "refresh_token", "refresh_token": refresh], initial: false)
        } catch SyncError.authorization {
            requiresAuthorization = true
            throw SyncError.authorization
        }
    }

    func denied(_ token: String) {
        // A late response must not invalidate a newer session.
        guard cached?.value == token else { return }
        cached = nil
        requiresAuthorization = true
    }

    func disconnect() throws {
        guard !exchanging else { throw SyncError.busy }
        listener?.cancel()
        pending = nil
        cached = nil
        requiresAuthorization = true
        try secrets.replace(nil)
    }

    private func exchange(_ values: [String: String], initial: Bool) async throws -> String {
        exchanging = true
        defer { exchanging = false }
        var fields = values
        fields["client_id"] = client
        var request = URLRequest(url: URL(string: "https://api.dropboxapi.com/oauth2/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(form(fields).utf8)
        let reply = try await http.send(request, limit: 32768)
        if reply.status == 429 { throw SyncError.throttled }
        if (500...599).contains(reply.status) { throw SyncError.offline }
        guard reply.status == 200, let tokens = try? JSONDecoder().decode(Tokens.self, from: reply.body),
              tokens.access_token.wire(8192), (1...86400).contains(tokens.expires_in),
              tokens.account_id == account || (!initial && tokens.account_id == nil),
              tokens.scope != nil || !initial else { throw SyncError.authorization }
        if let scope = tokens.scope {
            let granted = Set(scope.split(separator: " ").map(String.init))
            guard granted == Set(scopes) else { throw SyncError.authorization }
        }
        if let token = tokens.refresh_token {
            guard token.wire(8192) else { throw SyncError.authorization }
            try secrets.replace(token)
        } else if initial { throw SyncError.authorization }
        requiresAuthorization = false
        cached = (tokens.access_token, .now + .seconds(max(0, tokens.expires_in - 60)))
        return tokens.access_token
    }
}

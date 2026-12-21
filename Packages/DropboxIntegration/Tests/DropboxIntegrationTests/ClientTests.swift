import Darwin
import Foundation
import CryptoKit
import IntakePersistence
import IntakeSecurity
import Testing
@testable import DropboxIntegration

private final class Memory: Secrets, @unchecked Sendable {
    private let lock = NSLock()
    private var token: String?
    func read() -> String? { lock.withLock { token } }
    func replace(_ token: String?) { lock.withLock { self.token = token } }
}

private actor Script: HTTP {
    var requests = [URLRequest]()
    var replies = [Reply]()
    func add(_ items: [Reply]) { replies += items }
    func send(_ request: URLRequest, limit: Int) throws -> Reply {
        requests.append(request)
        guard !replies.isEmpty else { throw SyncError.invalid }
        return replies.removeFirst()
    }
}

private func reply(_ code: Int, _ body: String = "") -> Reply { Reply(status: code, body: Data(body.utf8)) }
private let token = reply(200, """
    {"access_token":"synthetic","refresh_token":"offline+sample","expires_in":3600,
    "scope":"files.metadata.read files.content.read","account_id":"sample"}
    """)
private let callback = URL(string: "test-inbox://callback")!
private func setup(_ http: Script, _ vault: Memory) throws -> OAuth {
    try OAuth(client: "fixture", account: "sample", redirect: callback, secrets: vault, http: http)
}

@Test func oneUsePKCE() async throws {
    let vault = Memory(), http = Script()
    let oauth = try setup(http, vault)
    let url = try await oauth.begin()
    let fields = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
    func value(_ key: String) -> String { fields.first { $0.name == key }!.value! }
    #expect(value("scope") == "files.content.read files.metadata.read")
    #expect(value("code_challenge_method") == "S256")
    #expect(value("token_access_type") == "offline")
    let returned = URL(string: "test-inbox://callback?code=fake%2Bcode&state=" + value("state"))!
    await http.add([token])
    try await oauth.complete(returned)
    #expect(vault.read() == "offline+sample")
    let first = try #require(await http.requests.first)
    let form = String(decoding: first.httpBody!, as: UTF8.self)
    #expect(form.contains("code=fake%2Bcode") && !form.contains("secret"))
    let verifier = try #require(form.split(separator: "&").first { $0.hasPrefix("code_verifier=") })
    let digest = SHA256.hash(data: Data(verifier.dropFirst("code_verifier=".count).utf8))
    let expected = Data(digest).base64EncodedString().replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    #expect(expected == value("code_challenge"))
    await #expect(throws: SyncError.authorization) { try await oauth.complete(returned) }
    _ = try await oauth.begin()
    await #expect(throws: SyncError.authorization) { try await oauth.complete(returned) }
    #expect(await http.requests.count == 1)
    try await oauth.disconnect()
    #expect(vault.read() == nil)
}

@Test func wrongGrantRejected() async throws {
    for change in [("sample\"", "other\""), ("files.content.read", "files.content.read files.content.write")] {
        let vault = Memory(), http = Script()
        let oauth = try setup(http, vault)
        let url = try await oauth.begin()
        let fields = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        let state = fields.first { $0.name == "state" }!.value!
        let returned = URL(string: "test-inbox://callback?code=fake&state=" + state)!
        let response = String(decoding: token.body, as: UTF8.self).replacingOccurrences(of: change.0, with: change.1)
        await http.add([reply(200, response)])
        await #expect(throws: SyncError.authorization) { try await oauth.complete(returned) }
        #expect(vault.read() == nil)
    }
}

private func scriptedReader() throws -> ReaderBinding {
    try ReaderBinding(project: .qrssmac, environment: .intake, client: "fixture",
                      account: "sample", folderID: "sample-folder-qrssmac")
}

@Test func swappedOAuthClientOrAccountRejected() throws {
    let http = Script(), vault = Memory()
    for (client, account) in [("wrong", "sample"), ("fixture", "other")] {
        let oauth = try OAuth(client: client, account: account, redirect: callback, secrets: vault, http: http)
        #expect(throws: SyncError.authorization) {
            _ = try Client(binding: scriptedReader(), oauth: oauth, http: http)
        }
    }
}

@Test func foreignBindingStopsBeforeHTTP() async throws {
    let http = Script(), vault = Memory()
    let reader = try scriptedReader()
    let client = try Client(binding: reader, oauth: setup(http, vault), http: http)
    let file = SampleProvider.sample(.qrssmac, receipt: false)
    for foreign in [
        try SampleProvider(.wsprrypi).binding,
        try ReaderBinding(project: .qrssmac, environment: .qualification, client: "fixture",
                          account: "sample", folderID: "sample-folder-qrssmac"),
        try ReaderBinding(project: .qrssmac, environment: .intake, client: "fixture",
                          account: "sample", folderID: "replacement"),
        try ReaderBinding(project: .qrssmac, environment: .intake, client: "fixture",
                          account: "other", folderID: "sample-folder-qrssmac")
    ] {
        let object = try file.object(.ciphertext, namespace: foreign.namespace, maximum: 1024)
        await #expect(throws: SyncError.invalid) { _ = try await client.download(object) }
    }
    await #expect(throws: SyncError.invalid) {
        _ = try await client.page(root: "/_Qualification/Incoming", cursor: "wrong")
    }
    #expect(await http.requests.isEmpty)
}

@Test func refreshAndRevocation() async throws {
    let vault = Memory(), http = Script()
    vault.replace("offline+sample")
    let client = try Client(binding: scriptedReader(), oauth: setup(http, vault), http: http)
    await http.add([token, reply(401), token, reply(200, #"{"cursor":"a","has_more":false,"entries":[]}"#),
                    reply(409, #"{"error":{".tag":"reset"}}"#), reply(409, #"{"error":{".tag":"path"}}"#),
                    reply(429), reply(401), reply(400)])
    let page = try await client.page(root: "/Incoming", cursor: nil)
    #expect(page.cursor == "a")
    for error in [SyncError.reset, .missing, .throttled, .authorization] {
        await #expect(throws: error) { _ = try await client.page(root: "/Incoming", cursor: "a") }
    }
    let requests = await http.requests
    await #expect(throws: SyncError.authorization) { _ = try await client.page(root: "/Incoming", cursor: "a") }
    #expect(await http.requests.count == 9)
    #expect(requests.count == 9)
    #expect(String(decoding: requests[0].httpBody!, as: UTF8.self).contains("refresh_token=offline%2Bsample"))
    #expect(requests[0].value(forHTTPHeaderField: "Authorization") == nil)
    #expect(requests[1].value(forHTTPHeaderField: "Authorization") == "Bearer synthetic")
    #expect(requests[4].url?.path == "/2/files/list_folder/continue")
}

@Test func temporaryTokenFailuresAndRenewedDenial() async throws {
    let vault = Memory(), http = Script()
    vault.replace("fixture")
    let oauth = try setup(http, vault)
    let client = try Client(binding: scriptedReader(), oauth: oauth, http: http)
    await http.add([reply(429), reply(503), token, reply(401), token, reply(401)])
    for error in [SyncError.throttled, .offline, .authorization, .authorization] {
        await #expect(throws: error) { _ = try await client.page(root: "/Incoming", cursor: nil) }
    }
    #expect(await http.requests.count == 6)
    let url = try await oauth.begin()
    let fields = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
    let state = fields.first { $0.name == "state" }!.value!
    await http.add([token, reply(200, #"{"cursor":"resumed","has_more":false,"entries":[]}"#)])
    try await oauth.complete(URL(string: "test-inbox://callback?code=fake&state=" + state)!)
    #expect(try await client.page(root: "/Incoming", cursor: nil).cursor == "resumed")
}

private struct TrustedFixture: Authority {
    let binding: Commitment
    func current(_ item: Declaration) -> Commitment? { binding }
}

@Test func clientToVerifierAndReplacement() async throws {
    let root = URL(fileURLWithPath: "/private/tmp").appendingPathComponent("si-http-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let vault = Memory(), http = Script()
    vault.replace("fixture")
    let client = try Client(binding: scriptedReader(), oauth: setup(http, vault), http: http)
    let store = try Coordinator(root: root)
    let sync = Discovery(provider: client, store: store)
    let file = SampleProvider.sample(.qrssmac, receipt: false)
    let cipher = SampleProvider.bytes(file.path)
    let artifact = String(repeating: "2", count: 32)
    let name = String(file.path.split(separator: "/").last!)
    let key = "qrssmac-bundle-2026-12"
    let id = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    let raw = Data("""
        {"schema":"qrssmac.support.receipt","schema_version":1,"project_id":"qrssmac",
        "case_id":"0000-0000-0000","artifact_id":"\(artifact)","created_at_utc":"2026-12-01T00:00:00Z",
        "app_version":"fixture","bundle_encryption_key_id":"\(key)","archive_format":"zip",
        "archive_size":1,"archive_sha256":"\(Fingerprint.calculate(Data([0])).sha256)",
        "encrypted_filename":"\(name)","encrypted_size":\(cipher.count),
        "encrypted_sha256":"\(Fingerprint.calculate(cipher).sha256)"}
        """.utf8)
    var receipt = SampleProvider.sample(.qrssmac, receipt: true)
    receipt.hash = Fingerprint.calculate(raw).dropbox
    receipt.size = raw.count
    let binding = try Commitment(project: .qrssmac, submission: id, revision: 1, caseID: "0000-0000-0000",
        artifact: artifact, key: key, filename: name, receiptHash: Fingerprint.calculate(raw).sha256,
        ciphertextHash: Fingerprint.calculate(cipher).sha256,
        receipt: receipt.object(.receipt, namespace: client.binding.namespace, maximum: 16384),
        ciphertext: file.object(.ciphertext, namespace: client.binding.namespace, maximum: 1024))
    func page(_ entries: [Entry], _ cursor: String) throws -> Reply {
        try Reply(status: 200, body: JSONEncoder().encode(Page(entries: entries, cursor: cursor, has_more: false)))
    }
    func replies(_ entry: Entry, _ bytes: Data) throws -> [Reply] {
        let info = try JSONEncoder().encode(entry)
        let meta = Reply(status: 200, body: info)
        return [meta, Reply(status: 200, body: bytes, result: String(decoding: info, as: UTF8.self)), meta]
    }
    try await http.add([token, page([receipt, file], "one")] + replies(receipt, raw) + replies(file, cipher))
    #expect(await sync.sync(.qrssmac) == .current(downloaded: 1, unmatched: 0))
    let (_, evidence) = try await sync.evidence(project: .qrssmac, submission: id)
    let verifier = Verifier(coordinator: store, authority: TrustedFixture(binding: binding), approved: [.qrssmac: [key]])
    _ = try await verifier.verify(evidence)
    var changed = file
    changed.revision = "b2"
    try await http.add([page([changed], "two"), reply(429)])
    #expect(await sync.sync(.qrssmac) == .retry)
    await #expect(throws: StoreError.invalidTransition) { _ = try await verifier.verify(evidence) }
}

@Test func revisionBoundDownload() async throws {
    let vault = Memory(), http = Script()
    vault.replace("fixture")
    let client = try Client(binding: scriptedReader(), oauth: setup(http, vault), http: http)
    let entry = SampleProvider.sample(.qrssmac, receipt: false)
    let object = try entry.object(.ciphertext, namespace: client.binding.namespace, maximum: 1024)
    let data = SampleProvider.bytes(entry.path)
    let meta = Reply(status: 200, body: try JSONEncoder().encode(entry))
    var json = try JSONSerialization.jsonObject(with: meta.body) as! [String: Any]
    json[".tag"] = nil
    let header = String(decoding: try JSONSerialization.data(withJSONObject: json), as: UTF8.self)
    let payload = Reply(status: 200, body: data, result: header)
    var changed = entry
    changed.revision = "bad"
    let stale = Reply(status: 200, body: try JSONEncoder().encode(changed))
    await http.add([token, meta, payload, meta, stale, meta, payload, stale, meta,
                    Reply(status: 200, body: data + Data([0]), result: header), meta,
                    Reply(status: 200, body: data, result: nil)])
    #expect(try await client.download(object) == data)
    for error in [SyncError.changed, .changed, .limit, .changed] {
        await #expect(throws: error) { _ = try await client.download(object) }
    }
    let requests = await http.requests
    let arg = requests[2].value(forHTTPHeaderField: "Dropbox-API-Arg")!
    #expect(arg.contains("rev:a1"))
    #expect(requests.allSatisfy { ["/oauth2/token","/2/files/download","/2/files/get_metadata"].contains($0.url!.path) })
}

private typealias Return = LoopbackCallback

private func browserRequest(_ query: String, host: String = "localhost:53682") -> String {
    "GET /dropbox/oauth/callback?\(query) HTTP/1.1\r\nHost: \(host)\r\n\r\n"
}

@Test func strictCallback() throws {
    let query = "state=sample&code=fake%2Bcode"
    let request = browserRequest(query)
    let uri = "http://localhost:53682/dropbox/oauth/callback"
    #expect(Return.redirect.absoluteString == uri)
    #expect(Return.parse(Data(request.utf8), state: "sample") == .accepted(URL(string: uri + "?" + query)!))
    #expect(Return.parse(Data(browserRequest("error=access_denied&state=sample").utf8), state: "sample") == .denied)
    for bad in [browserRequest(query, host: "localhost:53681"), browserRequest(query, host: "unexpected.invalid"),
                browserRequest("state=other&code=fake"), browserRequest("code=fake"), browserRequest("state=sample&code="),
                browserRequest(query + "&code=two"), browserRequest(query + "&state=sample"), browserRequest(query + "#x"),
                browserRequest("state=sample&code=%00"), browserRequest(query + "&extra=1"),
                request.replacingOccurrences(of: "GET ", with: "POST "),
                request.replacingOccurrences(of: "/callback?", with: "/callback/?"),
                request.replacingOccurrences(of: "Host:", with: "Host: localhost:53682\r\nHost:"),
                request.replacingOccurrences(of: "Host:", with: "Transfer-Encoding: chunked\r\nHost:"),
                String(request.dropLast()), request + request, String(repeating: "a", count: 16385)] {
        #expect(Return.parse(Data(bad.utf8), state: "sample") == .invalid)
    }
    for url in ["http://example.org/", uri + "/", uri + "?x", uri + "#bad", "http://127.0.0.1:53682/dropbox/oauth/callback"] {
        #expect(throws: SyncError.invalid) {
            _ = try OAuth(client: "fixture", account: "sample", redirect: URL(string: url)!,
                          secrets: Memory(), http: Script())
        }
    }
}

// Numeric loopback only. No resolver, proxy, browser, or provider connection.
private func deliver(_ query: String, ipv6: Bool) throws {
    let fd = socket(ipv6 ? AF_INET6 : AF_INET, SOCK_STREAM, 0)
    guard fd >= 0 else { throw SyncError.offline }
    defer { close(fd) }
    func connectLocal<T>(_ address: inout T) throws {
        let rc = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<T>.size))
            }
        }
        guard rc == 0 else { throw SyncError.offline }
    }
    if ipv6 {
        var a = sockaddr_in6()
        a.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        a.sin6_family = sa_family_t(AF_INET6)
        a.sin6_addr = in6addr_loopback
        a.sin6_port = UInt16(53682).bigEndian
        try connectLocal(&a)
    } else {
        var a = sockaddr_in()
        a.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        a.sin_family = sa_family_t(AF_INET)
        a.sin_addr.s_addr = UInt32(INADDR_LOOPBACK).bigEndian
        a.sin_port = UInt16(53682).bigEndian
        try connectLocal(&a)
    }
    let message = browserRequest(query)
    let written = message.withCString { send(fd, $0, message.utf8.count, 0) }
    guard written == message.utf8.count else { throw SyncError.offline }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["SUPPORT_TEST_LOOPBACK"] == "1"))
func syntheticBrowserReturn() async throws {
    let vault = Memory(), http = Script()
    let oauth = try OAuth(client: "fixture", account: "sample", redirect: Return.redirect, secrets: vault, http: http)
    await #expect(throws: SyncError.invalid) { _ = try await oauth.begin() }
    await #expect(throws: SyncError.offline) {
        try await oauth.authorizeLocally { _ in throw SyncError.offline }
    }
    for ipv6 in [false, true] {
        // Deliberately end at a scripted 400 response. No credential is issued.
        await http.add([reply(400)])
        await #expect(throws: SyncError.authorization) {
            try await oauth.authorizeLocally { request in
                let query = try #require(URLComponents(url: request, resolvingAgainstBaseURL: false)?.queryItems)
                #expect(query.contains(URLQueryItem(name: "redirect_uri", value: Return.redirect.absoluteString)))
                let state = try #require(query.first { $0.name == "state" }?.value)
                try deliver("state=wrong&code=fake", ipv6: ipv6)
                try deliver("state=" + state + "&code=fixture%2Breturn", ipv6: ipv6)
            }
        }
        let calls = await http.requests
        #expect(calls.count == (ipv6 ? 2 : 1))
        let form = String(decoding: try #require(calls.last?.httpBody), as: UTF8.self)
        #expect(form.contains("redirect_uri=http%3A%2F%2Flocalhost%3A53682%2Fdropbox%2Foauth%2Fcallback"))
        #expect(form.contains("code=fixture%2Breturn"))
        #expect(vault.read() == nil)
        #expect(throws: SyncError.offline) { try deliver("state=wrong", ipv6: ipv6) }
    }
    await #expect(throws: SyncError.authorization) {
        _ = try await Return.receive(state: "sample", until: .now + .milliseconds(100)) {}
    }
    await #expect(throws: SyncError.authorization) {
        _ = try await Return.receive(state: "sample", until: .now + .seconds(2)) {
            try deliver("state=sample&error=access_denied", ipv6: false)
        }
    }
    let (presented, opened) = AsyncStream<Void>.makeStream()
    let session = Task {
        defer { opened.finish() }
        try await oauth.authorizeLocally { _ in opened.yield(()) }
    }
    for await _ in presented { break }
    // Neither a stray callback nor a background refresh can consume the active attempt.
    await #expect(throws: SyncError.busy) { try await oauth.complete(Return.redirect) }
    await #expect(throws: SyncError.busy) { _ = try await oauth.bearer() }
    await #expect(throws: SyncError.busy) {
        try await oauth.authorizeLocally { _ in Issue.record("duplicate presentation") }
    }
    try await oauth.disconnect()
    await #expect(throws: CancellationError.self) { try await session.value }
    #expect(await http.requests.count == 2)
    #expect(throws: SyncError.offline) { try deliver("state=wrong", ipv6: false) }

    let (ready, signal) = AsyncStream<Void>.makeStream()
    let waiting = Task {
        defer { signal.finish() }
        return try await Return.receive(state: "sample", until: .now + .seconds(3)) { signal.yield(()) }
    }
    for await _ in ready { break }
    await #expect(throws: SyncError.busy) {
        _ = try await Return.receive(state: "other", until: .now + .seconds(1)) { Issue.record("port conflict") }
    }
    waiting.cancel()
    await #expect(throws: CancellationError.self) { _ = try await waiting.value }
    #expect(throws: SyncError.offline) { try deliver("state=wrong", ipv6: true) }
}

@Test func betaIncomingIdentity() async throws {
    let http = Script(), vault = Memory()
    vault.replace("fixture")
    let binding = try ReaderBinding(project: .wsprrypi, environment: .intake, client: "fixture",
                                    account: "sample", folderID: "id:expected")
    let client = try Client(binding: binding, oauth: setup(http, vault), http: http)
    await http.add([token, reply(200, #"{".tag":"folder","id":"id:expected","path_display":"/Incoming"}"#),
                   reply(200, #"{".tag":"folder","id":"id:other","path_display":"/Incoming"}"#)])
    try await client.verifyIncoming()
    await #expect(throws: SyncError.folderIdentity) { try await client.verifyIncoming() }
    await http.add([
        reply(200, #"{"entries":[{".tag":"folder","id":"id:expected","path_display":"/Incoming"}],"cursor":"one","has_more":false}"#),
        reply(200, #"{"entries":[{".tag":"folder","id":"id:other","path_display":"/Incoming"}],"cursor":"two","has_more":false}"#)
    ])
    let first = try await client.page(root: "/Incoming", cursor: nil)
    #expect(first.entries.isEmpty && first.cursor == "one")
    await http.add([
        reply(200, #"{"entries":[{".tag":"deleted","path_display":"/Incoming"}],"cursor":"three","has_more":false}"#),
        reply(200, #"{"entries":[{".tag":"file","id":"id:expected","path_display":"/Incoming"}],"cursor":"four","has_more":false}"#),
        reply(200, #"{"entries":[{".tag":"folder","id":"id:expected","path_display":"/Incoming"},{".tag":"deleted","path_display":"/Incoming/child"}],"cursor":"five","has_more":true}"#)
    ])
    for _ in 0..<3 {
        await #expect(throws: SyncError.folderIdentity) {
            try await client.page(root: "/Incoming", cursor: first.cursor)
        }
    }
    let mixed = try await client.page(root: "/Incoming", cursor: first.cursor)
    #expect(mixed.entries.map(\.path) == ["/Incoming/child"])
    #expect(mixed.cursor == "five" && mixed.has_more)
}

@Test func invitationManagementAndReceiptBinding() async throws {
    let script = Script(), secrets = Memory()
    let client = InvitationClient(http: script, secrets: secrets)
    let id = UUID().uuidString.lowercased(), artifact = String(repeating: "a", count: 32)
    let stem = UUID().uuidString.lowercased()
    let caseID = "0123-4567-89AB"
    await #expect(throws: SyncError.authorization) { try await client.create(id) }
    secrets.replace(String(repeating: "a", count: 64))
    let status = """
    {"id":"\(id)","expires":123,"stem":"\(stem)","state":"consumed","case_id":"\(caseID)","artifact_id":"\(artifact)"}
    """
    await script.add([reply(201, #"{"id":"\#(id)","pin":"012345"}"#),
                      reply(200,status), reply(200,status), reply(200,status), reply(503,"")])
    #expect(try await client.create(id) == "012345")
    let row = try await client.redemption(stem)
    #expect(try await client.revoke(id).state == "consumed")
    let mismatched = UUID().uuidString.lowercased()
    await #expect(throws: SyncError.invalid) { try await client.status(mismatched) }
    await #expect(throws: SyncError.invalid) { try await client.create(id) }
    let calls = await script.requests
    #expect(calls.count == 5)
    for (index, req) in calls.enumerated() {
        #expect(req.url?.host == "support.wsprrypi.net")
        #expect(req.httpMethod == "POST")
        let expected = index == 1 ? ["stem":stem] : ["id":index == 3 ? mismatched : id]
        #expect(try JSONDecoder().decode([String:String].self, from: req.httpBody!) == expected)
    }
    let hash = String(repeating: "0", count: 64)
    let json = """
    {"schema_version":1,"project_id":"wsprrypi","case_id":"\(caseID)","artifact_id":"\(artifact)",
    "encrypted_sha256":"\(hash)","archive_sha256":"\(hash)","encrypted_size":10,"archive_size":5,
    "encrypted_filename":"wsprrypi-support-\(caseID)-\(artifact).tar.gz.age",
    "archive_filename":"source.tar.gz","created_at_utc":"2026-12-17T00:00:00Z",
    "bundle_encryption_key_id":"wsprrypi-bundle-2026-01","issue_url":null,"upload_state":"encrypted_artifact_downloaded"}
    """
    func pair(_ receipt: String) -> DirectSnapshot {
        DirectSnapshot(issue:nil, receipt:Data(receipt.utf8), cipher:Data())
    }
    try row.validate(pair(json), for:stem)
    try await retainedRedemption(row, receipt: Data(json.utf8), stem: stem)
    #expect(throws: SyncError.invalid) { try row.validate(pair(json), for:"other") }
    for wrong in [json.replacingOccurrences(of: caseID, with: "AAAA-BBBB-CCCC"),
                  json.replacingOccurrences(of: artifact, with: String(repeating:"b",count:32)),
                  json.replacingOccurrences(of: "null", with: #""https://github.com/WsprryPi/WsprryPi/issues/123""#)] {
        #expect(throws: VerificationError.binding) { try row.validate(pair(wrong), for:stem) }
    }
}

@Test func grantPagesAreBoundedAndDistinct() async throws {
    let script = Script(), secrets = Memory()
    let client = InvitationClient(http: script, secrets: secrets)
    secrets.replace(String(repeating: "a", count: 64))
    func grant(_ n: Int) -> String {
        #"{"seq":\#(n),"issued":123,"stem":"123-\#(UUID().uuidString.lowercased())","invitation":null}"#
    }
    let page = (1...64).map(grant).joined(separator: ",")
    let id = UUID(), stem = UUID().uuidString.lowercased()
    let pin = #"{"seq":65,"issued":124,"stem":"anonymous-\#(stem)","invitation":"\#(id)"}"#
    await script.add([reply(200,#"{"rows":[\#(page)]}"#),reply(200,#"{"rows":[\#(pin)]}"#),
                      reply(200,#"{"rows":[\#(grant(2))]}"#),
                      reply(200,#"{"rows":[{"seq":1,"issued":1,"stem":"anonymous-\#(stem)"}]}"#)])
    let rows = try await client.grants()
    #expect(rows.count == 65 && rows.first?.issue == "123" && rows.last?.invitation == id)
    let requests = await script.requests
    #expect(requests[1].url?.path == "/v1/invitations/grants")
    #expect(try JSONDecoder().decode([String:String].self, from: requests[1].httpBody!) == ["after":"64"])
    await #expect(throws: SyncError.invalid) { try await client.grants() }
    await #expect(throws: SyncError.invalid) { try await client.grants() }
}

@MainActor @Test func concernReopenAndCorrection() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let key = String(repeating: "a", count: 64)
    let store = try BookStore(root: root, namespace: key)
    let initial = try store.load()
    var book = initial
    var record = Concern()
    record.invitations = [UUID(),UUID()]
    record.notes = "Synthetic"
    book.records.append(record)
    try store.save(book, replacing: initial)
    var copy = try BookStore(root: root, namespace: key).load()
    #expect(copy == book)
    #expect(copy.records[0].callsign == nil && copy.records[0].email == nil)
    copy.records[0].contact = "Private contact notes"
    #expect(copy.records[0].inboxEmail.isEmpty)
    copy.records[0].contact = "old@example.invalid"
    #expect(copy.records[0].inboxEmail == "old@example.invalid")
    copy.records[0].email = "new@example.invalid"
    copy.records[0].callsign = "K0ABC"
    #expect(copy.records[0].inboxEmail == "new@example.invalid")
    copy.records[0].issue = "123"
    try store.save(copy, replacing: book)
    #expect(try store.load().match(issue: "123", invitation: nil).count == 1)
    #expect(copy.match(issue: "123", invitation: UUID()).isEmpty)
    #expect(copy.match(issue: nil, invitation: record.invitations.last).first?.issue == "123")
    #expect(throws: SyncError.changed) { try store.save(book, replacing: initial) }
    var bad = copy
    bad.records[0].issue = "0123"
    #expect(throws: SyncError.invalid) { try store.save(bad, replacing: copy) }
    bad = copy
    bad.records[0].invitations += record.invitations
    #expect(throws: SyncError.invalid) { try store.save(bad, replacing: copy) }
    #expect(try store.load() == copy)
    let otherKey = String(repeating:"b",count:64)
    let other = try BookStore(root: root, namespace: otherKey)
    #expect(try other.load().records.isEmpty)
    let original = root.appendingPathComponent("Support Inbox Contacts " + key + "/local.json")
    let swapped = root.appendingPathComponent("Support Inbox Contacts " + otherKey + "/local.json")
    try FileManager.default.copyItem(at: original, to: swapped)
    #expect(throws: SyncError.invalid) { try other.load() }
    try Data("broken".utf8).write(to: original)
    #expect(throws: (any Error).self) { try store.save(book, replacing: copy) }
    #expect(try Data(contentsOf: original) == Data("broken".utf8))
}

@Test func observationIncludesRefusedFiles() throws {
    var scan = Observation()
    let stem = "123-" + UUID().uuidString.lowercased()
    let prefix = "/Incoming/" + stem
    var entry = Entry(tag:"file", path:prefix + ".receipt.json", id:"id:receipt", revision:"1",
                      hash:String(repeating:"0",count:64),size:16385)
    try scan.apply(entry)
    try scan.apply(entry)
    try scan.apply(Entry(tag:"file",path:prefix + ".tar.gz.age",id:"id:archive",revision:"1",size:30_000_000))
    try scan.apply(Entry(tag:"file",path:"/Incoming/odd",id:"id:unknown",revision:"1",size:7))
    let snapshot = try scan.summary()
    #expect(snapshot.bytes == 30_016_392 && snapshot.rejected == 2 && snapshot.unknown == 1)
    entry.size = 20
    #expect(throws: SyncError.changed) { try scan.apply(entry) }
    entry.revision = "2"
    try scan.apply(entry)
    try scan.apply(Entry(tag:"deleted",path:prefix + ".tar.gz.age"))
    #expect(try scan.summary().bytes == 27)
    #expect(try scan.summary().partial == 1)
    #expect(try scan.summary().objects[stem] == "receipt ")
    #expect(throws: SyncError.invalid) { try scan.apply(Entry(tag:"file",path:"/Incoming/broken")) }
}

private actor CleanupHTTP: HTTP {
    enum Mode { case normal, lost, lostSecond, replacement, wrongFolder, denied, badResponse, replacedSecond }
    var files: [Entry]
    var mode: Mode = .normal
    var deletes = [String]()
    init(_ files: [Entry]) { self.files = files }
    func configure(_ mode: Mode) { self.mode = mode }
    func send(_ request: URLRequest, limit: Int) throws -> Reply {
        guard request.url?.host == "api.dropboxapi.com", request.httpMethod == "POST" else { throw SyncError.invalid }
        if request.url?.path == "/oauth2/token" {
            return reply(200, #"{"access_token":"fake","refresh_token":"cleanup","account_id":"offline","scope":"files.content.write files.metadata.read","expires_in":3600}"#)
        }
        guard request.value(forHTTPHeaderField:"Authorization") == "Bearer fake", let data = request.httpBody,
              let args = try? JSONDecoder().decode([String:String].self, from:data), let path = args["path"]
        else { throw SyncError.authorization }
        if request.url?.path == "/2/files/get_metadata" {
            if path == "/Incoming" {
                return Reply(status:200,body:try JSONEncoder().encode(Entry(tag:"folder",path:path,id:mode == .wrongFolder ? "other" : "fixture")))
            }
            if var file = files.first(where: { $0.path == path || $0.id == path }) {
                if mode == .replacement { file.id = "id:other" }
                return Reply(status:200,body:try JSONEncoder().encode(file))
            }
            return reply(409,#"{"error":{".tag":"path","path":{".tag":"not_found"}}}"#)
        }
        guard request.url?.path == "/2/files/delete_v2", let file = files.first,
              args == ["path":file.path,"parent_rev":file.revision!] else { throw SyncError.invalid }
        deletes.append(path)
        if mode == .denied { return reply(401) }
        files.removeFirst()
        if mode == .lost || (mode == .lostSecond && deletes.count == 2) { throw SyncError.offline }
        if mode == .badResponse { return reply(200,"{}") }
        if mode == .replacedSecond && !files.isEmpty { files[0].revision = "replacement" }
        return Reply(status:200,body:try JSONEncoder().encode(["metadata":file]))
    }
}

@Test @MainActor private func realAdapterOffline() async throws {
    for mode in [CleanupHTTP.Mode.normal,.lost,.lostSecond,.replacement,.wrongFolder,.denied,.badResponse,.replacedSecond] {
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let mock = try Mock()
        let store = try Coordinator(root:root)
        let source = Discovery(provider:mock,store:store)
        let stem = "42-" + UUID().uuidString.lowercased()
        let files = [".receipt.json",".tar.gz.age"].map { suffix in
            let path = "/Incoming/" + stem + suffix
            let bytes = SampleProvider.bytes(path)
            return Entry(tag:"file",path:path,id:"id:"+UUID().uuidString,revision:"abcd",
                         hash:Fingerprint.calculate(bytes).dropbox,size:bytes.count)
        }
        await mock.add(files,"scan")
        _ = await source.sync(.wsprrypi)
        let item = try #require(try await source.candidates().first)
        try await source.decide(item,.archive,report:source.maintenance())
        try await source.decide(item,.reject,report:source.maintenance())
        let history = try await source.maintenance()
        let row = try #require(history.rows.first)
        let http = CleanupHTTP(files)
        let secrets = Memory()
        let oauth = try OAuth(client:"mock",account:"offline",redirect:callback,secrets:secrets,http:http,cleanup:true)
        #expect(throws:SyncError.authorization) { try Client(binding:mock.binding,oauth:oauth,http:http) }
        let url = try await oauth.begin()
        let query = URLComponents(url:url,resolvingAgainstBaseURL:false)!.queryItems!
        #expect(query.first { $0.name == "scope" }?.value == "files.content.write files.metadata.read")
        let state = try #require(query.first { $0.name == "state" }?.value)
        try await oauth.complete(URL(string:"test-inbox://callback?code=fake&state="+state)!)
        let grant = UploadGrant(seq:1,stem:stem,issued:1_800_000_000_000,invitation:nil)
        #expect(!DropboxRemoval.settled(grant,row:row,now:grant.issued+3_599_999))
        #expect(DropboxRemoval.settled(grant,row:row,now:grant.issued+3_600_000))
        #expect(!DropboxRemoval.settled(grant,row:row,now:grant.issued-1))
        let adapter = DropboxRemoval(binding:mock.binding,oauth:oauth,http:http,grants:{[grant]},clock:{grant.issued+3_600_000})
        adapter.active = { true }
        let action = SubmissionActions(source:source,authority:adapter)
        _ = try await action.preview(item.id,report:history)
        #expect(await http.deletes.isEmpty)
        await http.configure(mode)
        if mode == .normal {
            try await action.confirm(item.id)
            #expect(await http.deletes == files.map(\.path))
        } else {
            do { try await action.confirm(item.id); Issue.record("unsafe success") } catch {}
            let sent = await http.deletes.count
            let expected = mode == .lostSecond ? 2 : (mode == .wrongFolder || mode == .replacement ? 0 : 1)
            #expect(sent == expected)
            if mode == .replacedSecond || mode == .lostSecond {
                let record = try JSONDecoder().decode(Journal.self,from:await store.operation(item.id))
                #expect(record.confirmed == [files[0]] && record.liability == files[1].size)
            }
            if mode == .lost {
                do { _ = try await action.reconcile(item.id); Issue.record("unearned credit") } catch ActionBlock.unknown {}
                let log = try JSONDecoder().decode(Journal.self,from:await store.operation(item.id))
                #expect(log.open && log.credit == 0)
                #expect(await http.deletes.count == 1)
            }
        }
    }
}

@Test func cleanupTransportIsolation() async throws {
    // All of these must fail before URLSession construction, even with networking denied.
    for (transport, endpoint) in [
        (HTTPS(), "https://api.dropboxapi.com/2/files/delete_v2"),
        (HTTPS(invitations: true), "https://api.dropboxapi.com/2/files/delete_v2"),
        (HTTPS(cleanup: true), "https://api.dropboxapi.com/2/files/delete_batch"),
        (HTTPS(cleanup: true), "https://api.dropboxapi.com/2/files/permanently_delete"),
        (HTTPS(cleanup: true), "https://api.dropboxapi.com/2/files/delete_v2?extra=true"),
        (HTTPS(cleanup: true), "https://api.dropboxapi.com/2/files/list_folder"),
        (HTTPS(cleanup: true), "https://content.dropboxapi.com/2/files/download")
    ] {
        var request = URLRequest(url: URL(string: endpoint)!)
        request.httpMethod = "POST"
        await #expect(throws: SyncError.invalid) { try await transport.send(request, limit: 256) }
    }
    let vault = Memory(), http = Script()
    let oauth = try OAuth(client: "fixture", account: "sample", redirect: callback,
                          secrets: vault, http: http, cleanup: true)
    for scope in ["files.content.read files.metadata.read", "files.content.write",
                  "files.content.write files.metadata.read sharing.write"] {
        let url = try await oauth.begin()
        let state = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "state" }?.value)
        await http.add([reply(200, """
            {"access_token":"fake","refresh_token":"never","account_id":"sample","scope":"\(scope)","expires_in":3600}
            """)])
        let returned = URL(string: "test-inbox://callback?code=fake&state=" + state)!
        await #expect(throws: SyncError.authorization) { try await oauth.complete(returned) }
        #expect(vault.read() == nil)
    }
}

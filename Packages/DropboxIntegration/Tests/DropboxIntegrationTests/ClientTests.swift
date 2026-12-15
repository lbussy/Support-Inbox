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

@Test func refreshAndRevocation() async throws {
    let vault = Memory(), http = Script()
    vault.replace("offline+sample")
    let client = try Client(namespace: "sample", oauth: setup(http, vault), http: http)
    await http.add([token, reply(401), token, reply(200, #"{"cursor":"a","has_more":false,"entries":[]}"#),
                    reply(409, #"{"error":{".tag":"reset"}}"#), reply(409, #"{"error":{".tag":"path"}}"#),
                    reply(429), reply(401), reply(400)])
    let page = try await client.page(root: "/sample", cursor: nil)
    #expect(page.cursor == "a")
    for error in [SyncError.reset, .missing, .throttled, .authorization] {
        await #expect(throws: error) { _ = try await client.page(root: "/sample", cursor: "a") }
    }
    let requests = await http.requests
    await #expect(throws: SyncError.authorization) { _ = try await client.page(root: "/sample", cursor: "a") }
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
    let client = Client(namespace: "sample", oauth: oauth, http: http)
    await http.add([reply(429), reply(503), token, reply(401), token, reply(401)])
    for error in [SyncError.throttled, .offline, .authorization, .authorization] {
        await #expect(throws: error) { _ = try await client.page(root: "/sample", cursor: nil) }
    }
    #expect(await http.requests.count == 6)
    let url = try await oauth.begin()
    let fields = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
    let state = fields.first { $0.name == "state" }!.value!
    await http.add([token, reply(200, #"{"cursor":"resumed","has_more":false,"entries":[]}"#)])
    try await oauth.complete(URL(string: "test-inbox://callback?code=fake&state=" + state)!)
    #expect(try await client.page(root: "/sample", cursor: nil).cursor == "resumed")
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
    let client = try Client(namespace: "sample", oauth: setup(http, vault), http: http)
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
        receipt: receipt.object(.receipt, namespace: "sample", maximum: 16384),
        ciphertext: file.object(.ciphertext, namespace: "sample", maximum: 1024))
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
    let client = try Client(namespace: "sample", oauth: setup(http, vault), http: http)
    let entry = SampleProvider.sample(.qrssmac, receipt: false)
    let object = try entry.object(.ciphertext, namespace: "sample", maximum: 1024)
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

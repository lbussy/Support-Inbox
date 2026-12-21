import Foundation

@MainActor final class DropboxRemoval: RemovalAuthority {
    let binding: ReaderBinding
    let oauth: OAuth
    let http: any HTTP
    let grants: @Sendable () async throws -> [UploadGrant]
    let clock: @Sendable () -> Int64
    var scope: String { binding.namespace }
    var busy = false
    var epoch = UUID()
    var authorized: Bool { oauth.cleanupMatches(binding) && binding.project == .wsprrypi && binding.environment == .intake }
    var authoritative: Bool { authorized }
    var active: @MainActor () -> Bool = { false }
    private var receipts = [UUID: [Entry]]()
    private var issued: Int64?

    init(binding: ReaderBinding, oauth: OAuth, http: any HTTP,
         grants: @escaping @Sendable () async throws -> [UploadGrant],
         clock: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) }) {
        self.binding = binding
        self.oauth = oauth
        self.http = http
        self.grants = grants
        self.clock = clock
    }

    func checkpoint(_ boundary: RemovalBoundary) throws {}
    func proved(_ target: Entry, token: UUID) -> Bool { receipts[token]?.contains(target) == true }

    private func bearer() async throws -> String {
        guard authorized, active() else { throw ActionBlock.authorization }
        do { return try await oauth.bearer() } catch { throw ActionBlock.authorization }
    }

    private func send(_ path: String, _ data: Data, token: String) async throws -> Data {
        var request = URLRequest(url: URL(string: "https://api.dropboxapi.com/2/files/" + path)!)
        request.httpMethod = "POST"
        request.httpBody = data
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        try Task.checkCancellation()
        guard active() else { throw ActionBlock.authorization }
        let reply = try await http.send(request, limit: 65536)
        if reply.status == 401 || reply.status == 403 {
            await oauth.denied(token)
            throw ActionBlock.authorization
        }
        guard reply.status == 200, reply.body.count <= 65536 else {
            if path == "get_metadata", reply.status == 409,
               let body = try? JSONSerialization.jsonObject(with: reply.body) as? [String:Any],
               let error = body["error"] as? [String:Any], error[".tag"] as? String == "path",
               let detail = error["path"] as? [String:Any], detail[".tag"] as? String == "not_found" {
                throw SyncError.missing
            }
            throw ActionBlock.mismatch
        }
        return reply.body
    }

    private func metadata(_ path: String, token: String) async throws -> Entry? {
        do {
            let data = try await send("get_metadata", JSONEncoder().encode(["path":path]), token: token)
            return try JSONDecoder().decode(Entry.self, from: data)
        } catch SyncError.missing { return nil }
    }

    private func folder(_ token: String) async throws {
        guard let root = try await metadata("/Incoming", token: token), root.tag == "folder",
              root.path == "/Incoming", root.id == binding.folderID else { throw ActionBlock.mismatch }
    }

    func present(_ target: Entry) async throws -> Bool {
        let token = try await bearer()
        try await folder(token)
        guard let id = target.id, try await metadata(target.path, token: token) == target,
              try await metadata(id, token: token) == target else { return false }
        return true
    }

    static func settled(_ grant: UploadGrant, row: ReviewRow, now: Int64) -> Bool {
        grant.stem == row.candidate.stem && grant.invitation == row.proof.flatMap { UUID(uuidString: $0.id) }
            && (row.candidate.invitationStem == nil || grant.invitation != nil)
            && grant.issued >= 1_000_000_000_000 && now >= grant.issued && now - grant.issued >= 3_600_000
    }

    func require(_ plan: Plan, removed: [Entry]) async throws {
        guard plan.scope == scope, plan.epoch == epoch, active(), authorized,
              plan.original == plan.row.members, removed == Array(plan.original.prefix(removed.count)),
              removed.count < plan.original.count else { throw ActionBlock.mismatch }
        let token = try await bearer()
        let matching: [UploadGrant]
        do { matching = try await grants().filter { $0.stem == plan.row.candidate.stem } }
        catch { throw ActionBlock.age }
        guard matching.count == 1, let grant = matching.first,
              Self.settled(grant, row: plan.row, now: clock()) else { throw ActionBlock.age }
        if issuedToken != plan.token {
            receipts.removeAll()
            issuedToken = plan.token
            issued = grant.issued
        }
        guard issued == grant.issued else { throw ActionBlock.age }
        try await folder(token)
        for entry in plan.original {
            let current = try await metadata(entry.path, token: token)
            if removed.contains(entry) {
                guard current == nil, let id = entry.id, try await metadata(id, token: token) == nil
                else { throw ActionBlock.mismatch }
            } else if current != entry { throw ActionBlock.mismatch }
        }
        guard epoch == plan.epoch, active() else { throw ActionBlock.mismatch }
    }
    private var issuedToken: UUID?

    func remove(_ request: ConditionalRemoval, plan: Plan, removed: [Entry]) async throws -> Bool {
        struct Result: Decodable { let metadata: Entry }
        let token = try await bearer()
        try await folder(token)
        guard plan.scope == scope, request.target == plan.original.dropFirst(removed.count).first,
              try await metadata(request.target.path, token: token) == request.target,
              epoch == plan.epoch, issuedToken == plan.token, let issued, issued <= Int64.max - 3_600_000,
              clock() >= issued + 3_600_000
        else { throw ActionBlock.mismatch }
        let data = try await send("delete_v2", request.body, token: token)
        guard try JSONDecoder().decode(Result.self, from: data).metadata == request.target else { throw ActionBlock.mismatch }
        receipts[plan.token, default: []].append(request.target)
        return true
    }
}

extension BetaReader {
    @MainActor public func configureCleanupGuard(_ valid: @escaping @MainActor () -> Bool) {
        removal.active = valid
    }

    @MainActor public func cleanupGrant(forget: Bool, present: @escaping @MainActor @Sendable (URL) throws -> Void) async throws {
        guard !removal.busy else { throw SyncError.busy }
        removal.busy = true
        defer { removal.busy = false }
        removal.epoch = UUID()
        if forget { try await removal.oauth.disconnect() }
        else { try await removal.oauth.authorizeLocally(present: present) }
    }
}

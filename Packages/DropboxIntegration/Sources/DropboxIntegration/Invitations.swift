import Foundation
import IntakeSecurity

// Only an authenticated status response may correlate a Dropbox stem with a
// redemption. The record does not authenticate either file's contents.
struct InvitationRecord: Codable, Equatable, Sendable {
    let id: String
    let expires: Int64
    let state: String
    let case_id, artifact_id, stem: String?

    func validate(_ pair: DirectSnapshot, for expected: String) throws {
        guard stem == expected, state == "consumed", pair.issue == nil,
              let case_id, let artifact_id else { throw SyncError.invalid }
        try InvitationBinding.check(pair.receipt, caseID: case_id, artifact: artifact_id)
    }
}

struct InvitationClient: Sendable {
    let http: any HTTP
    let secrets: any Secrets

    private func request(_ action: String, _ id: String, byStem: Bool = false) async throws -> Data {
        guard action == "grants" ? (Int(id).map { $0 >= 0 && String($0) == id } == true) :
                UUID(uuidString: id)?.uuidString.lowercased() == id,
              let token = try secrets.read(), token.utf8.count == 64,
              token.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              let url = URL(string: "https://support.wsprrypi.net/v1/invitations/" + action)
        else { throw SyncError.authorization }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode([action == "grants" ? "after" : (byStem ? "stem" : "id"): id])
        let limit = action == "grants" ? 16384 : 512
        let reply = try await http.send(req, limit: limit)
        if action == "create" && reply.status == 409 { throw SyncError.busy }
        guard reply.status == (action == "create" ? 201 : 200), reply.body.count <= limit
        else { throw SyncError.invalid }
        return reply.body
    }

    func grants() async throws -> [UploadGrant] {
        struct Batch: Decodable { let rows: [UploadGrant] }
        var grants = [UploadGrant]()
        var stems = Set<String>(), invitations = Set<UUID>()
        var cursor = 0
        for _ in 0..<64 {
            let data = try await request("grants", String(cursor))
            let batch = try JSONDecoder().decode(Batch.self, from: data)
            guard batch.rows.count <= 64 else { throw SyncError.limit }
            for row in batch.rows {
                guard row.seq == cursor + 1, row.issued > 0,
                      directStem("/Incoming/" + row.stem + ".receipt.json", root: "/Incoming", project: .wsprrypi) == row.stem,
                      stems.insert(row.stem).inserted,
                      row.stem.hasPrefix("anonymous-") == (row.invitation != nil)
                else { throw SyncError.invalid }
                if let id = row.invitation, !invitations.insert(id).inserted { throw SyncError.invalid }
                cursor = row.seq
                grants.append(row)
            }
            if batch.rows.count < 64 { return grants }
        }
        throw SyncError.limit
    }

    func status(_ id: String) async throws -> InvitationRecord {
        let row = try JSONDecoder().decode(InvitationRecord.self, from: await request("status", id))
        guard row.id == id else { throw SyncError.invalid }
        return row
    }

    func redemption(_ stem: String) async throws -> InvitationRecord {
        let bytes = try await request("status", stem, byStem: true)
        let row = try JSONDecoder().decode(InvitationRecord.self, from: bytes)
        guard row.stem == stem, row.state == "consumed" else { throw SyncError.invalid }
        return row
    }

    func create(_ id: String) async throws -> String {
        struct Issued: Decodable { let id, pin: String }
        let grant = try JSONDecoder().decode(Issued.self, from: await request("create", id))
        guard grant.id == id, grant.pin.utf8.count == 6, grant.pin.utf8.allSatisfy({ (48...57).contains($0) })
        else { throw SyncError.invalid }
        return grant.pin
    }

    func revoke(_ id: String) async throws -> InvitationRecord {
        let row = try JSONDecoder().decode(InvitationRecord.self, from: await request("revoke", id))
        guard row.id == id, row.state != "active" else { throw SyncError.invalid }
        return row
    }
}

// The Mac reader never needs the Dropbox writer or the PIN verifier key.
extension BetaReader {
    func invitationClient(_ role: String) -> InvitationClient {
        InvitationClient(http: HTTPS(invitations: true),
            secrets: Keychain(app: "invitation." + role, account: namespace, loginOnly: true))
    }

    public func issueInvitation(_ id: UUID) async throws -> String {
        try await invitationClient("admin").create(id.uuidString.lowercased())
    }

    public func invitationState(_ id: UUID, revoke: Bool) async throws -> String {
        let key = id.uuidString.lowercased()
        let row: InvitationRecord
        if revoke { row = try await invitationClient("admin").revoke(key) }
        else { row = try await invitationClient("status").status(key) }
        switch row.state {
        case "active":
            let expiry = Date(timeIntervalSince1970: Double(row.expires) / 1000)
            return "Active until " + expiry.formatted()
        case "revoked": return "Revoked"
        case "expired": return "Expired"
        case "consumed":
            guard let stem = row.stem, UUID(uuidString: stem) != nil, let code = row.case_id,
                  code.utf8.count == 14, code.range(of: "^[0-9A-HJKMNP-TV-Z]{4}(-[0-9A-HJKMNP-TV-Z]{4}){2}$", options: .regularExpression) != nil else { throw SyncError.invalid }
            return "Redeemed · Case " + code + " · " + String(stem.prefix(8)) + ". Check both files before issuing another PIN."
        default: throw SyncError.invalid
        }
    }
}

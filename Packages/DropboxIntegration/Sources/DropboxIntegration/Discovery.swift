import Foundation
import IntakePersistence
import IntakeSecurity

private struct Pair: Codable, Equatable {
    let receipt, ciphertext: Entry
    let generation: Int64
    let localReceipt: UUID
    let identity, artifact: UUID

    func item(_ project: Project, receipt isReceipt: Bool) -> Declaration {
        Declaration(project: project, identity: isReceipt ? localReceipt : identity,
                    revision: generation, artifact: artifact,
                    bytes: Int64((isReceipt ? receipt : ciphertext).size ?? 0))
    }
}

private func identifier(_ hex: String) -> UUID? {
    guard hex.utf8.count == 32, hex.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
    else { return nil }
    var value = hex
    for i in [20,16,12,8] { value.insert("-", at: value.index(value.startIndex, offsetBy: i)) }
    return UUID(uuidString: value)
}

private struct Inventory: Codable {
    let namespace: String
    let root: String
    var cursor: String?
    var files = [String: Entry]()
    var pairs = [String: Pair]()
    var rebuilding = true
    var more = true
    var unmatched = 0
    var invalid = false

    mutating func apply(_ page: Page, project: Project, generation: Int64) throws -> [Declaration] {
        guard page.entries.count <= 2048, page.cursor.wire(8192),
              !page.has_more || page.cursor != cursor else { throw SyncError.limit }
        for entry in page.entries {
            let path = entry.path
            guard path.utf8.count <= 1024, path.utf8.allSatisfy({ (32...126).contains($0) }),
                  path.lowercased().hasPrefix(root.lowercased() + "/") else { throw SyncError.invalid }
            let parts = path.dropFirst(root.count + 1).split(separator: "/", omittingEmptySubsequences: false)
            guard parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else { throw SyncError.invalid }
            let key = path.lowercased()
            switch entry.tag {
            case "deleted", "folder":
                files[key] = nil
                if entry.tag == "deleted" {
                    for k in files.keys.filter({ $0.hasPrefix(key + "/") }) { files[k] = nil }
                }
            case "file":
                // Both applications list the same relative root. Reject foreign files
                // before advancing the cursor, including on intermediate pages.
                guard (parts.count == 2 && parts[1].hasPrefix(project.rawValue + "-support-")) ||
                      directStem(path, root: root, project: project) != nil,
                      let id = entry.id, id.wire(256) else { throw SyncError.invalid }
                if let previous = files.first(where: { $0.value.id == id }) { files[previous.key] = nil }
                for k in files.keys.filter({ $0.hasPrefix(key + "/") }) { files[k] = nil }
                files[key] = entry
            default: throw SyncError.invalid
            }
            guard files.count <= 1024 else { throw SyncError.limit }
        }
        cursor = page.cursor
        more = page.has_more
        // A delete and a reappearance can straddle pages. Fence reads until the final view is known.
        if more { return [] }
        rebuilding = false
        var groups = [String: [Entry]]()
        invalid = false
        unmatched = 0
        for entry in files.values {
            if let stem = directStem(entry.path, root: root, project: project) {
                groups["direct:" + stem, default: []].append(entry)
                continue
            }
            let parts = entry.path.dropFirst(root.count + 1).split(separator: "/")
            guard parts.count == 2, entry.path.hasPrefix(root + "/"),
                  identifier(String(parts[0])) != nil else { invalid = true; continue }
            groups[String(parts[0]), default: []].append(entry)
        }
        var next = [String: Pair]()
        for (folder, entries) in groups {
            let receipts = entries.filter { $0.path.hasSuffix(".receipt.json") }
            let suffix = "." + project.archive + ".age"
            let payloads = entries.filter { $0.path.hasSuffix(suffix) }
            guard entries.count == receipts.count + payloads.count, receipts.count <= 1, payloads.count <= 1,
                  receipts.allSatisfy({ (try? $0.object(.receipt, namespace: namespace, maximum: 16384)) != nil }),
                  payloads.allSatisfy({ (try? $0.object(.ciphertext, namespace: namespace, maximum: project.encryptedLimit)) != nil })
            else { invalid = true; continue }
            guard let r = receipts.first, let c = payloads.first else { unmatched += 1; continue }
            let stem = String(c.path.dropLast(suffix.count))
            if folder.hasPrefix("direct:") {
                guard r.id != c.id, r.path == stem + ".receipt.json" else { invalid = true; continue }
                // Local storage handles only. No authenticated declaration accompanies a link.
                if let old = pairs[folder], old.receipt == r && old.ciphertext == c {
                    next[folder] = old
                } else {
                    next[folder] = Pair(receipt: r, ciphertext: c, generation: generation,
                                        localReceipt: UUID(), identity: UUID(), artifact: UUID())
                }
                continue
            }
            let prefix = root + "/" + folder + "/" + project.rawValue + "-support-"
            let logical = String(stem.dropFirst(prefix.count))
            guard let id = identifier(folder), let artifact = identifier(String(stem.suffix(32))),
                  stem.hasPrefix(prefix), logical.range(of: "^[0-9A-HJKMNP-TV-Z]{4}(-[0-9A-HJKMNP-TV-Z]{4}){2}-[0-9a-f]{32}$",
                                                       options: .regularExpression) != nil,
                  r.path == c.path + ".receipt.json" || r.path == stem + ".receipt.json",
                  r.id != c.id else { invalid = true; continue }
            if let old = pairs[folder], old.receipt == r && old.ciphertext == c {
                next[folder] = old
            } else {
                next[folder] = Pair(receipt: r, ciphertext: c, generation: generation,
                                    localReceipt: UUID(), identity: id, artifact: artifact)
            }
        }
        let stale = pairs.filter { next[$0.key] != $0.value }.values.flatMap {
            [$0.item(project, receipt: true), $0.item(project, receipt: false)]
        }
        pairs = next
        return stale
    }
}

public actor Discovery {
    private let environment: IntakeEnvironment
    private let providers: [Project: any Provider]
    private let store: Coordinator
    private var busy = false
    private var refreshed = false
    private var completedDirect = Set<UUID>()

    init(provider: any Provider, store: Coordinator, environment: IntakeEnvironment = .intake) {
        self.environment = environment
        self.providers = [provider.binding.project: provider]
        self.store = store
    }

    private init(samples root: URL) throws {
        environment = .intake
        providers = try [.wsprrypi: SampleProvider(.wsprrypi), .qrssmac: SampleProvider(.qrssmac)]
        store = try Coordinator(root: root)
    }

    public static func simulation(root: URL) throws -> Discovery {
        try Discovery(samples: root)
    }

    private func load(_ project: Project) async throws -> (Int64, Inventory) {
        let (generation, bytes) = try await store.dropboxPage(project)
        guard let provider = providers[project], provider.binding.project == project,
              provider.binding.environment == environment else { throw SyncError.invalid }
        if generation == 0 { return (0, Inventory(namespace: provider.binding.namespace, root: environment.root)) }
        let state = try JSONDecoder().decode(Inventory.self, from: bytes)
        guard state.namespace == provider.binding.namespace, state.root == environment.root else { throw SyncError.invalid }
        return (generation, state)
    }

    public func sync(_ project: Project) async -> SyncStatus {
        guard !busy else { return .checking }
        busy = true
        refreshed = false
        completedDirect.removeAll()
        defer { busy = false }
        do {
            guard let provider = providers[project] else { throw SyncError.invalid }
            var (generation, state) = try await load(project)
            for _ in 0..<8 {
                try Task.checkCancellation()
                var stale = [Declaration]()
                var missing = false
                do {
                    let page = try await provider.page(root: state.root, cursor: state.cursor)
                    guard generation < Int64.max else { throw SyncError.limit }
                    var next = state
                    do {
                        stale = try next.apply(page, project: project, generation: generation + 1)
                        state = next
                    } catch {
                        // A rejected page may include a deletion or replacement. Keep the old
                        // cursor for replay, but fence its evidence until reconciliation.
                        if !state.more && !state.rebuilding && !state.pairs.isEmpty {
                            state.rebuilding = true
                            try await store.recordDropboxPage(project, after: generation,
                                inventory: JSONEncoder().encode(state), rebuilding: true, stale: [])
                        }
                        throw error
                    }
                } catch let error as SyncError where error == .missing || error == .reset {
                    missing = error == .missing
                    if !missing && state.cursor == nil { throw SyncError.invalid }
                    state.files = [:]
                    state.cursor = nil
                    state.more = true
                    state.rebuilding = true
                }
                try Task.checkCancellation()
                try await store.recordDropboxPage(project, after: generation, inventory: JSONEncoder().encode(state),
                                                  rebuilding: state.rebuilding || state.more, stale: stale)
                generation += 1
                if missing { return .missing }
                if !state.more { break }
            }
            guard !state.more else { return .more }
            var downloaded = 0, budget = 4, retry = false, review = state.invalid
            for key in state.pairs.keys.sorted() {
                guard let pair = state.pairs[key] else { continue }
                if key.hasPrefix("direct:") { review = true }
                do {
                    for receipt in [true, false] {
                        try Task.checkCancellation()
                        let item = pair.item(project, receipt: receipt)
                        let id = try await store.admit(item)
                        let job = try await store.snapshot(id)
                        guard job.disposition == "open" else { throw SyncError.invalid }
                        if job.job == "done" { continue }
                        guard job.due <= Int64(Date().timeIntervalSince1970) else { throw SyncError.changed }
                        guard budget > 0 else { return .more }
                        budget -= 1
                        let remote = try (receipt ? pair.receipt : pair.ciphertext).object(
                            receipt ? .receipt : .ciphertext, namespace: provider.binding.namespace,
                            maximum: receipt ? 16384 : project.encryptedLimit)
                        let lease = try await store.claim(id)
                        do {
                            let data = try await provider.download(remote)
                            try Task.checkCancellation()
                            guard data.count == remote.size, Fingerprint.calculate(data).dropbox == remote.contentHash
                            else { throw SyncError.changed }
                            try await store.finish(lease, data: data)
                        } catch let failure as SyncError where [.authorization, .offline, .throttled].contains(failure) {
                            try await store.pause(lease)
                            throw failure
                        } catch is CancellationError {
                            try await store.pause(lease)
                            throw CancellationError()
                        } catch {
                            try await store.fail(lease)
                            throw error
                        }
                    }
                    if key.hasPrefix("direct:") { completedDirect.insert(pair.identity) }
                    downloaded += 1
                } catch SyncError.invalid { review = true }
                  catch SyncError.changed { retry = true }
            }
            refreshed = true
            if review { return .review }
            if retry { return .retry }
            return .current(downloaded: downloaded, unmatched: state.unmatched)
        } catch SyncError.authorization { return .authorization }
          catch SyncError.offline { return .offline }
          catch SyncError.throttled { return .retry }
          catch { return .review }
    }

    func candidates() async throws -> [DirectCandidate] {
        guard !busy, environment == .intake else { throw SyncError.busy }
        guard refreshed else { throw SyncError.changed }
        busy = true
        defer { busy = false }
        let (_, state) = try await load(.wsprrypi)
        guard !state.more, !state.rebuilding else { throw SyncError.changed }
        return state.pairs.keys.sorted().compactMap { key in
            guard key.hasPrefix("direct:"), let pair = state.pairs[key], completedDirect.contains(pair.identity),
                  let stem = directStem(pair.ciphertext.path, root: state.root, project: .wsprrypi),
                  key == "direct:" + stem else { return nil }
            return DirectCandidate(id: pair.identity, stem: stem)
        }
    }

    func snapshot(_ candidate: DirectCandidate) async throws -> DirectSnapshot {
        guard !busy, environment == .intake else { throw SyncError.busy }
        guard refreshed else { throw SyncError.changed }
        busy = true
        defer { busy = false }
        let (generation, state) = try await load(.wsprrypi)
        guard !state.more, !state.rebuilding,
              completedDirect.contains(candidate.id),
              let pair = state.pairs["direct:" + candidate.stem], pair.identity == candidate.id,
              pair.receipt.path == state.root + "/" + candidate.stem + ".receipt.json",
              pair.ciphertext.path == state.root + "/" + candidate.stem + ".tar.gz.age"
        else { throw SyncError.changed }
        func read(_ receipt: Bool) async throws -> Data {
            let object = try (receipt ? pair.receipt : pair.ciphertext).object(
                receipt ? .receipt : .ciphertext, namespace: state.namespace,
                maximum: receipt ? 16384 : Project.wsprrypi.encryptedLimit)
            let file = try await store.openDownloaded(pair.item(.wsprrypi, receipt: receipt))
            defer { try? file.close() }
            var bytes = Data()
            while let part = try file.read(upToCount: 65536), !part.isEmpty {
                try Task.checkCancellation()
                guard bytes.count + part.count <= object.size else { throw SyncError.limit }
                bytes.append(part)
            }
            guard bytes.count == object.size, Fingerprint.calculate(bytes).dropbox == object.contentHash
            else { throw SyncError.changed }
            return bytes
        }
        let receipt = try await read(true)
        let cipher = try await read(false)
        guard try await store.dropboxPage(.wsprrypi).generation == generation else { throw SyncError.changed }
        return DirectSnapshot(issue: candidate.issue, receipt: receipt, cipher: cipher)
    }

    /// Only a separate, authenticated authority can turn this evidence into a transport result.
    public func evidence(project: Project, submission: UUID) async throws -> (Declaration, Evidence) {
        guard !busy else { throw SyncError.busy }
        let (generation, state) = try await load(project)
        guard !state.more, !state.rebuilding,
              let pair = state.pairs.first(where: { !$0.key.hasPrefix("direct:") && $0.value.identity == submission })?.value else { throw SyncError.changed }
        let item = pair.item(project, receipt: false)
        let handle = try await store.openDownloaded(pair.item(project, receipt: true))
        defer { try? handle.close() }
        let raw = try handle.read(upToCount: 16385) ?? Data()
        try await store.openDownloaded(item).close()
        guard try await store.dropboxPage(project).generation == generation else { throw SyncError.changed }
        let receipt = try pair.receipt.object(.receipt, namespace: state.namespace, maximum: 16384)
        let file = try pair.ciphertext.object(.ciphertext, namespace: state.namespace, maximum: project.encryptedLimit)
        guard raw.count == receipt.size, Fingerprint.calculate(raw).dropbox == receipt.contentHash else { throw SyncError.changed }
        return try (item, Evidence(item: item, raw: raw, receipt: receipt, ciphertext: file))
    }
}

public struct DirectCandidate: Identifiable, Sendable {
    #if DEBUG
    public static func synthetic(stem: String) -> Self { Self(id: UUID(), stem: stem) }
    #endif
    public let id: UUID
    public let stem: String
    public var invitationStem: String? {
        stem.hasPrefix("anonymous-") ? String(stem.dropFirst("anonymous-".count)) : nil
    }
    public var issue: String? { invitationStem == nil ? String(stem.prefix { $0 != "-" }) : nil }
}

public struct DirectSnapshot: Sendable {
    public let issue: String?
    public let receipt, cipher: Data
    public internal(set) var invitationID: UUID? = nil
}

/// A separate, read-only development connection. No writer secrets or sample cursors.
public struct BetaReader: Sendable {
    let client: Client
    private let source: Discovery

    public init(root: URL, app: String, account: String, incoming: String) throws {
        guard incoming.hasPrefix("id:"), account.hasPrefix("dbid:") else { throw SyncError.invalid }
        client = try Client.development(clientID: app, accountID: account, project: .wsprrypi,
                                        environment: .intake, folderID: incoming)
        let directory = root.appendingPathComponent("Support Inbox Beta " + client.binding.namespace)
        source = try Discovery(provider: client, store: Coordinator(root: directory))
    }

    public var namespace: String { client.binding.namespace }

    public func connect(_ present: @escaping @MainActor @Sendable (URL) throws -> Void) async throws {
        try await client.oauth.authorizeLocally(present: present)
    }

    public func disconnect() async throws { try await client.oauth.disconnect() }

    public func check() async throws -> (SyncStatus, [DirectCandidate]) {
        try await client.verifyIncoming()
        let status = await source.sync(.wsprrypi)
        switch status {
        case .current, .review:
            try await client.verifyIncoming()
            do { return (status, try await source.candidates()) }
            catch { throw SyncError.localInventory }
        default: return (status, [])
        }
    }

    public func snapshot(_ item: DirectCandidate) async throws -> DirectSnapshot {
        guard let id = item.invitationStem else { return try await source.snapshot(item) }
        let ledger = InvitationClient(http: HTTPS(invitations: true),
            secrets: Keychain(app: "invitation.status", account: namespace, loginOnly: true))
        let row = try await ledger.redemption(id)
        var pair = try await source.snapshot(item)
        try row.validate(pair, for: id)
        guard let invitation = UUID(uuidString: row.id) else { throw SyncError.invalid }
        pair.invitationID = invitation
        return pair
    }
}

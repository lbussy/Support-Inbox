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
    private var clock: @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970) }
    private var busy = false
    private var editing = 0
    private var dispatching = false
    private var refreshed = false
    private var completedDirect = Set<UUID>()

    init(provider: any Provider, store: Coordinator, environment: IntakeEnvironment = .intake, now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970) }) {
        clock = now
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
        do { return try await synchronize(project, folder: nil) }
        catch { return .review }
    }

    func synchronize(_ project: Project, folder: SyncFolder?) async throws -> SyncStatus {
        guard !busy, !dispatching else { return .checking }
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
                    let page: Page
                    if let local = provider as? LocalIncoming {
                        guard let folder else { throw SyncError.folderIdentity }
                        page = try await local.inventory(folder, previous: state.files)
                        state.files.removeAll()
                    } else {
                        page = try await provider.page(root: state.root, cursor: state.cursor)
                    }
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
                var change: MaintenanceChange?
                if project == .wsprrypi, environment == .intake {
                    let (before, old) = try await ledger(state)
                    var next = old
                    next.observe(state, now: clock())
                    change = try MaintenanceChange(before, JSONEncoder().encode(next))
                }
                try await store.recordDropboxPage(project, after: generation, inventory: JSONEncoder().encode(state),
                                                  rebuilding: state.rebuilding || state.more, stale: stale, maintenance: change)
                generation += 1
                if missing { return .missing }
                if !state.more { break }
            }
            guard !state.more else { return .more }
            if provider is LocalIncoming {
                completedDirect = Set(state.pairs.values.map(\.identity))
                refreshed = true
                return .current(downloaded: 0, unmatched: state.unmatched)
            }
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
          catch { throw error }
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

    func snapshot(_ candidate: DirectCandidate, retained: Bool = false) async throws -> DirectSnapshot {
        guard !busy, environment == .intake else { throw SyncError.busy }
        busy = true
        defer { busy = false }
        let (generation, state) = try await load(.wsprrypi)
        let pair: Pair
        var proof: InvitationRecord?
        if retained {
            let (_, history) = try await ledger(state)
            guard let row = history.rows.first(where: { $0.id == candidate.id && $0.stem == candidate.stem }),
                  row.archived, row.check != .quarantine, let saved = row.pair else { throw SyncError.changed }
            pair = saved
            proof = row.proof
        } else {
            guard refreshed, !state.more, !state.rebuilding,
                  completedDirect.contains(candidate.id),
                  let live = state.pairs["direct:" + candidate.stem], live.identity == candidate.id else { throw SyncError.changed }
            pair = live
        }
        guard pair.identity == candidate.id,
              pair.receipt.path == state.root + "/" + candidate.stem + ".receipt.json",
              pair.ciphertext.path == state.root + "/" + candidate.stem + ".tar.gz.age"
        else { throw SyncError.changed }
        func read(_ receipt: Bool) async throws -> Data {
            let object = try (receipt ? pair.receipt : pair.ciphertext).object(
                receipt ? .receipt : .ciphertext, namespace: state.namespace,
                maximum: receipt ? 16384 : Project.wsprrypi.encryptedLimit)
            if !retained, let local = providers[.wsprrypi] as? LocalIncoming {
                return try await local.download(object)
            }
            let item = pair.item(.wsprrypi, receipt: receipt)
            let file = retained ? try await store.openRetained(item) : try await store.openDownloaded(item)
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
        var copy = DirectSnapshot(issue: candidate.issue, receipt: receipt, cipher: cipher)
        if retained, let stem = candidate.invitationStem {
            guard let proof, let id = UUID(uuidString: proof.id) else { throw SyncError.invalid }
            try proof.validate(copy, for: stem)
            copy.invitationID = id
        }
        return copy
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

/// Existing installations keep their storage and PIN namespace. New readers need only a directory.
public struct BetaReader: Sendable {
    private let local: LocalIncoming
    private let source: Discovery

    public init(root: URL, app: String = "local", account: String = "local", incoming: String = "WsprryPi") throws {
        let binding = try ReaderBinding(project: .wsprrypi, environment: .intake, client: app, account: account, folderID: incoming)
        local = LocalIncoming(binding: binding)
        let directory = root.appendingPathComponent("Support Inbox Beta " + binding.namespace)
        source = try Discovery(provider: local, store: Coordinator(root: directory))
    }

    public var namespace: String { local.binding.namespace }
    public var skipped: Int { get async { await local.skipped } }

    public func check(_ folder: SyncFolder) async throws -> (SyncStatus, [DirectCandidate]) {
        let status = try await source.synchronize(.wsprrypi, folder: folder)
        guard case .current = status else { throw SyncError.localInventory }
        return (status, try await source.candidates())
    }

    public func knownInvitations() async throws -> [String: UUID] {
        let report = try await source.maintenance()
        var links = [String: UUID]()
        for row in report.rows where row.current {
            if let proof = row.proof { links[row.candidate.stem] = UUID(uuidString: proof.id) }
        }
        return links
    }

    public func snapshot(_ item: DirectCandidate) async throws -> DirectSnapshot {
        guard let id = item.invitationStem else { return try await source.snapshot(item) }
        var pair = try await source.snapshot(item)
        let row: InvitationRecord
        if let saved = try await source.maintenance().rows.first(where: { $0.id == item.id })?.proof {
            row = saved
        } else {
            row = try await invitationClient("status").redemption(id)
        }
        guard let invitation = UUID(uuidString: row.id) else { throw SyncError.invalid }
        try await source.bind(item, proof: row, copy: pair)
        pair.invitationID = invitation
        return pair
    }
}

public enum CaseDecision: String, Codable, Sendable { case active, kept, resolved, rejected }
public enum LocalCheck: String, Codable, Sendable { case unchecked, passed, quarantine }
public enum ReviewAction: Sendable {
    case keep, hold, release, resolve, reject, reopen, archive
    case interval(Int)
}

public struct ReviewRow: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    fileprivate let stem: String
    fileprivate let pair: Pair?
    fileprivate let single: Entry?
    let first: Int64
    var last: Int64
    var suspect = false
    public fileprivate(set) var current = true
    var resolved: Int64?
    var proof: InvitationRecord?
    public fileprivate(set) var decision = CaseDecision.active
    public fileprivate(set) var held = false
    public fileprivate(set) var archived = false
    public fileprivate(set) var check = LocalCheck.unchecked
    public var candidate: DirectCandidate { DirectCandidate(id: id, stem: stem) }
    public var complete: Bool { pair != nil }
    public var potentialBytes: Int64 {
        guard current, let pair, let r = pair.receipt.size, let c = pair.ciphertext.size,
              (1...16384).contains(r), c > 0, c <= Project.wsprrypi.encryptedLimit else { return 0 }
        return Int64(r) + Int64(c)
    }
    public var needsRedemption: Bool { candidate.invitationStem != nil && proof == nil }
    public var reference: String { (candidate.issue.map { "#" + $0 } ?? "Private") + " · " + id.uuidString.prefix(12) }
    var members: [Entry] { pair.map { [$0.receipt, $0.ciphertext] } ?? [single].compactMap { $0 } }
    public var details: [String] {
        members.map {
            ($0.path.hasSuffix(".receipt.json") ? "Receipt" : "Ciphertext") + " · "
                + ($0.size.map(String.init) ?? "unknown") + " bytes · "
                + String(
                    Fingerprint.calculate(Data(($0.id ?? "").utf8) + Data([0]) + Data(($0.revision ?? "").utf8)).sha256
                        .prefix(12))
        }
    }
    private func age(at now: Int64) -> Int64? {
        let base = resolved ?? first
        guard !suspect, first > 0, base >= first, now >= last, now >= base,
              (decision == .resolved) == (resolved != nil) else { return nil }
        return (now - base) / 86400
    }

    func needsReview(at now: Int64, days: Int) -> Bool {
        guard complete || current else { return false }
        guard let age = age(at: now) else { return true }
        return check == .quarantine || decision == .rejected || (!complete && age >= 14)
            || (resolved != nil && age >= days)
    }

    public func review(at now: Int64, days: Int) -> String {
        guard let age = age(at: now) else { return "Manual review · uncertain date" }
        let basis = resolved == nil ? "first observation" : "resolution"
        let status = !complete && !current ? "Earlier observation" : (needsReview(at: now, days: days) ? "Review due" : "Retain")
        return "\(status) · \(age) days since " + basis
    }
    public var reason: String {
        if held { return "On hold. Release to resume review." }
        if check == .quarantine { return "Quarantined. Review isolation before proceeding." }
        if !current && !complete { return "Historical member. Check the latest observation." }
        if !complete { return "Incomplete or invalid evidence. No confirmed pair." }
        if !current { return "Previous observation. Pair missing or changed." }
        return archived ? "Local archive retained." : "Archiving is optional."
    }
}

private struct ReviewLedger: Codable {
    let namespace, root: String
    var rows = [ReviewRow]()
    var revision = UUID()
    var days = 90
    mutating func observe(_ state: Inventory, now: Int64) {
        for i in rows.indices {
            rows[i].current = false
            if now < rows[i].last { rows[i].suspect = true }
            rows[i].last = max(now, rows[i].last)
        }
        for entry in state.files.values {
            guard let stem = directStem(entry.path, root: root, project: .wsprrypi) else { continue }
            // A page boundary is not a completed inventory. Keep newly seen members
            // individually until the final page establishes their exact pairing.
            let prior = state.pairs["direct:" + stem]
            if state.more, let prior, entry == prior.receipt || entry == prior.ciphertext { continue }
            let pair = state.more ? nil : prior
            if let pair, entry != pair.receipt { continue }
            let single = pair == nil ? entry : nil
            if let i = rows.firstIndex(where: { $0.pair == pair && $0.single == single }) {
                rows[i].current = true
                rows[i].last = now
            } else {
                rows.append(
                    ReviewRow(
                        id: pair?.identity ?? UUID(), stem: stem, pair: pair, single: single, first: now, last: now))
            }
        }
    }
}

public struct MaintenanceReport: Sendable {
    #if DEBUG
        public static func fixture() -> Self {
            let stem = "42-" + UUID().uuidString.lowercased()
            let entry = Entry(
                tag: "file", path: "/Incoming/" + stem + ".receipt.json", id: "id:fixture", revision: "r", hash: String(repeating: "1", count: 64), size: 256)
            let cipher = Entry(tag: "file", path: "/Incoming/" + stem + ".tar.gz.age", id: "id:cipher",
                               revision: "c", hash: String(repeating: "2", count: 64), size: 4096)
            let pair = Pair(receipt: entry, ciphertext: cipher, generation: 1, localReceipt: UUID(), identity: UUID(), artifact: UUID())
            let row = ReviewRow(id: pair.identity, stem: stem, pair: pair, single: nil, first: 100, last: 100)
            return Self(
                rows: [row], days: 90, now: 1_500_000, summary: "1 recorded · 4,352 bytes observed", attention: 0,
                completeScan: true, revision: UUID(), generation: 1, before: Data(), namespace: "fixture")
        }
    #endif
    public let rows: [ReviewRow]
    public let days: Int
    public let now: Int64
    public let summary: String
    public let attention: Int
    let completeScan: Bool
    let revision: UUID
    let generation: Int64
    let before: Data
    let namespace: String
}

extension Discovery {
    private func ledger(_ state: Inventory) async throws -> (Data, ReviewLedger) {
        let data = try await store.maintenance(.wsprrypi)
        let book =
            data.isEmpty
            ? ReviewLedger(namespace: state.namespace, root: state.root)
            : try JSONDecoder().decode(ReviewLedger.self, from: data)
        guard (30...90).contains(book.days), Set(book.rows.map(\.id)).count == book.rows.count,
              book.namespace == state.namespace, book.root == state.root else { throw SyncError.changed }
        return (data, book)
    }

    func maintenance() async throws -> MaintenanceReport {
        let (generation, state) = try await load(.wsprrypi)
        let (before, book) = try await ledger(state)
        let now = clock()
        let local = try await store.usage()
        let staging = try await store.reconciliationCount()
        guard try await store.dropboxPage(.wsprrypi).generation == generation else { throw SyncError.changed }
        let known = refreshed && !busy && !state.more && !state.invalid && !state.rebuilding && !before.isEmpty
        let usage =
            known
            ? "\(state.files.values.reduce(Int64(0)) { $0 + Int64($1.size ?? 0) }) bytes observed"
            : "Scan incomplete · usage unknown"
        let due = book.rows.filter { $0.needsReview(at: now, days: book.days) }.count
        let isolated = book.rows.filter { $0.check == .quarantine }.count
        let held = book.rows.filter(\.held).count
        let legacy = before.isEmpty && generation > 0 ? "Earlier inventory requires a new check. " : ""
        let summary = legacy +
            "\(due) need review · \(held) held · \(isolated) quarantined · \(book.rows.count) recorded · \(staging) staging files to reconcile\n\(local.stored) bytes in reader storage · "
            + usage
        return MaintenanceReport(
            rows: book.rows.sorted { $0.first != $1.first ? $0.first > $1.first : $0.id.uuidString < $1.id.uuidString },
            days: book.days, now: now, summary: summary, attention: due + staging + (known ? 0 : 1),
            completeScan: known, revision: book.revision, generation: generation, before: before,
            namespace: state.namespace)
    }

    private func edit(
        _ item: DirectCandidate, report: MaintenanceReport? = nil, hashes: [String] = [],
        update: (inout ReviewRow, inout Int) throws -> Void
    ) async throws {
        guard !dispatching else { throw SyncError.busy }
        editing += 1
        defer { editing -= 1 }
        let (generation, state) = try await load(.wsprrypi)
        let (before, old) = try await ledger(state)
        if let report {
            guard report.generation == generation, report.before == before, report.namespace == state.namespace else {
                throw SyncError.changed
            }
        }
        var book = old
        guard let i = book.rows.firstIndex(where: { $0.id == item.id && $0.stem == item.stem }) else {
            throw SyncError.changed
        }
        var row = book.rows[i]
        try update(&row, &book.days)
        var items = [Declaration]()
        if !hashes.isEmpty {
            guard let pair = row.pair, state.pairs["direct:" + item.stem] == pair, row.check != .quarantine,
                row.current, !row.archived, item.invitationStem == nil || row.proof != nil
            else { throw SyncError.changed }
            items = [true, false].map { pair.item(.wsprrypi, receipt: $0) }
            row.archived = true
        }
        book.revision = UUID()
        book.rows[i] = row
        try await store.saveMaintenance(
            .wsprrypi, generation: generation, change: MaintenanceChange(before, JSONEncoder().encode(book)),
            retaining: items, hashes: hashes)
    }

    func bind(_ item: DirectCandidate, proof: InvitationRecord, copy: DirectSnapshot) async throws {
        guard let stem = item.invitationStem, UUID(uuidString: proof.id) != nil else { throw SyncError.invalid }
        try proof.validate(copy, for: stem)
        try await edit(item) { row, _ in
            guard row.pair?.receipt.hash == Fingerprint.calculate(copy.receipt).dropbox,
                row.pair?.ciphertext.hash == Fingerprint.calculate(copy.cipher).dropbox,
                row.proof == nil || row.proof == proof
            else { throw SyncError.changed }
            row.proof = proof
        }
    }

    func decide(_ item: DirectCandidate, _ action: ReviewAction, report: MaintenanceReport) async throws {
        var hashes = [String]()
        if case .archive = action {
            let copy = try await snapshot(item)
            if providers[.wsprrypi] is LocalIncoming {
                guard let row = report.rows.first(where: { $0.id == item.id }), row.current, !row.archived,
                      row.check != .quarantine, !row.needsRedemption, let pair = row.pair else { throw SyncError.changed }
                for (receipt, data) in [(true, copy.receipt), (false, copy.cipher)] {
                    let job = try await store.admit(pair.item(.wsprrypi, receipt: receipt))
                    if try await store.snapshot(job).job != "done" {
                        let lease = try await store.claim(job)
                        do { try await store.finish(lease, data: data) }
                        catch { try? await store.pause(lease); throw error }
                    }
                }
            }
            hashes = [copy.receipt, copy.cipher].map { Fingerprint.calculate($0).sha256 }
        }
        let now = clock()
        try await edit(item, report: report, hashes: hashes) { row, days in
            if now < row.last { row.suspect = true }
            row.last = now
            switch action {
            case .hold: row.held = true
            case .release: row.held = false
            case .archive: break
            case .interval(let n):
                guard (30...90).contains(n) else { throw SyncError.invalid }
                days = n
            default:
                guard !row.held, row.complete else { throw SyncError.invalid }
                row.resolved = nil
                switch action {
                case .keep: row.decision = .kept
                case .resolve:
                    row.decision = .resolved
                    row.resolved = now
                case .reject: row.decision = .rejected
                case .reopen: row.decision = .active
                default: throw SyncError.invalid
                }
            }
        }
    }

    func inspected(_ item: DirectCandidate, copy: DirectSnapshot, result: InspectionReport?) async throws {
        try await edit(item) { row, _ in
            guard let pair = row.pair, pair.receipt.hash == Fingerprint.calculate(copy.receipt).dropbox,
                pair.ciphertext.hash == Fingerprint.calculate(copy.cipher).dropbox, item.issue == copy.issue,
                row.proof.flatMap({ UUID(uuidString: $0.id) }) == copy.invitationID,
                item.invitationStem == nil || copy.invitationID != nil
            else { throw SyncError.changed }
            if let result {
                guard result.checks == .encrypted, result.origin == .dropbox,
                    result.directBinding == Fingerprint.calculate(copy.cipher).sha256
                        + Fingerprint.calculate(copy.receipt).sha256, row.check != .quarantine
                else { throw SyncError.invalid }
                row.check = .passed
            } else {
                row.check = .quarantine
            }
        }
    }
}

extension BetaReader {
    public func maintenance() async throws -> MaintenanceReport { try await source.maintenance() }
    public func decide(_ item: DirectCandidate, _ action: ReviewAction, report: MaintenanceReport) async throws {
        try await source.decide(item, action, report: report)
    }
    public func archived(_ item: DirectCandidate) async throws -> DirectSnapshot {
        try await source.snapshot(item, retained: true)
    }
    public func inspected(_ item: DirectCandidate, copy: DirectSnapshot, result: InspectionReport?) async throws {
        try await source.inspected(item, copy: copy, result: result)
    }
}

extension Discovery {
    func withStableReport(scope: String, generation: Int64, revision: UUID, row: ReviewRow,
                          perform: @MainActor @Sendable () async throws -> Bool) async throws -> Bool {
        guard !busy, !dispatching, editing == 0 else { throw SyncError.busy }
        dispatching = true
        defer { dispatching = false }
        let report = try await maintenance()
        guard report.completeScan, report.namespace == scope, report.generation == generation,
              report.revision == revision, report.rows.contains(row) else { throw SyncError.changed }
        return try await perform()
    }
}

extension BetaReader {
    @MainActor public func actions() -> SubmissionActions { SubmissionActions(source: source, proof: ChosenFolder()) }
}

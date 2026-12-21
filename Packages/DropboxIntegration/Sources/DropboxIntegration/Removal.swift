import Foundation
import IntakePersistence

enum RemovalBoundary { case intent, pending, response(Int), recorded }

// Shared across all actions for one configured reader.
@MainActor protocol RemovalAuthority: AnyObject {
    var busy: Bool { get set }
    var epoch: UUID { get set }
    var authorized: Bool { get }
    var authoritative: Bool { get }
    var scope: String { get }
    func require(_ plan: Plan, removed: [Entry]) async throws
    func remove(_ request: ConditionalRemoval, plan: Plan, removed: [Entry]) async throws -> Bool
    func proved(_ target: Entry, token: UUID) -> Bool
    func present(_ target: Entry) async throws -> Bool
    func checkpoint(_ boundary: RemovalBoundary) throws
}

struct ConditionalRemoval {
    let target: Entry
    let endpoint = "/2/files/delete_v2"
    let body: Data

    init(_ entry: Entry, plan: Plan) throws {
        guard plan.targets.contains(entry), entry.tag == "file",
              let id = entry.id, id.hasPrefix("id:"), id.count > 3,
              let revision = entry.revision, revision.wire(128),
              directStem(entry.path, root: "/Incoming", project: .wsprrypi) == plan.row.candidate.stem
        else { throw SyncError.invalid }
        target = entry
        body = try JSONEncoder().encode(["path": entry.path, "parent_rev": revision])
    }
}

extension ReviewRow {
    func overlaps(_ other: ReviewRow) -> Bool {
        members.contains { a in other.members.contains { b in a.id == b.id || a.path == b.path } }
    }
}

extension MaintenanceReport {
    func matches(_ other: MaintenanceReport) -> Bool {
        namespace == other.namespace && generation == other.generation && revision == other.revision && before == other.before
    }
}

extension Coordinator {
    func hasConflictingOperation(for row: ReviewRow, includingSelf: Bool = false) throws -> Bool {
        for data in try operationRecords() {
            let log = try JSONDecoder().decode(Journal.self, from: data)
            guard let plan = log.attempts.last else { throw SyncError.invalid }
            if (includingSelf || plan.row.id != row.id) && plan.row.overlaps(row) &&
                (log.open || !log.confirmed.isEmpty) { return true }
        }
        return false
    }
}

struct Plan: Codable, Equatable {
    let token: UUID
    let scope: String
    let row: ReviewRow
    let original, targets: [Entry]
    let days: Int
    let generation: Int64
    let revision: UUID
    let epoch: UUID
    var proposed: Int { targets.reduce(0) { $0 + ($1.size ?? 0) } }
}

struct Journal: Codable {
    enum Outcome: String, Codable { case pending, removed, failed, present, cancelled, undispatched }
    var outcomes = [UUID: [Outcome]]()
    var attempts = [Plan]()
    var pending: Entry?
    var confirmed = [Entry]()
    var open = false
    var credit: Int { confirmed.reduce(0) { $0 + ($1.size ?? 0) } }
    var liability: Int { (attempts.first?.proposed ?? 0) - credit }
}

@MainActor final class Cleanup {
    let provider: any RemovalAuthority
    let source: Discovery
    let store: Coordinator
    let id: UUID
    private var offered: Plan?
    var raw = Data()
    var log = Journal()
    init(_ provider: any RemovalAuthority, _ source: Discovery, _ store: Coordinator, _ id: UUID) {
        self.provider = provider
        self.source = source
        self.store = store
        self.id = id
    }

    func load() async throws {
        raw = try await store.operation(id)
        log = raw.isEmpty ? Journal() : try JSONDecoder().decode(Journal.self, from: raw)
    }

    func save() async throws {
        let data = try JSONEncoder().encode(log)
        try await store.journal(id, change: MaintenanceChange(raw, data))
        raw = data
    }

    func validate(_ plan: Plan, remote: Bool = true) async throws {
        let row = plan.row
        guard provider.authorized, provider.authoritative, provider.scope == plan.scope,
              log.confirmed.count < plan.original.count,
              log.confirmed == Array(plan.original.prefix(log.confirmed.count)) else { throw SyncError.invalid }
        guard row.complete, row.current || log.confirmed.count == 1, row.archived, !row.held, !row.suspect,
            row.check != .quarantine,
            row.decision == .rejected || (row.decision == .resolved && row.check == .passed),
            plan.original.count == 2, plan.original == row.members,
            plan.original[0].id != plan.original[1].id
        else { throw SyncError.invalid }
        _ = try await source.snapshot(row.candidate, retained: true)
        let report = try await source.maintenance()
        guard report.namespace == plan.scope, report.rows.contains(row), report.days == plan.days,
            report.generation == plan.generation, plan.epoch == provider.epoch,
            report.completeScan, report.revision == plan.revision, report.now >= row.last, row.first > 0
        else { throw SyncError.changed }
        // Confirmed outcomes are durable. Fresh metadata must still prove the survivor.
        for member in log.confirmed {
            guard log.attempts.contains(where: { attempt in
                guard attempt.original == plan.original, attempt.scope == plan.scope,
                      let index = attempt.targets.firstIndex(of: member),
                      let outcomes = log.outcomes[attempt.token], outcomes.indices.contains(index) else { return false }
                return outcomes[index] == .removed
            }) else { throw SyncError.changed }
        }
        guard !report.rows.contains(where: { other in
            other.id != row.id && (other.held || other.check == .quarantine) && other.overlaps(row)
        }) else { throw SyncError.changed }
        guard !(try await store.hasConflictingOperation(for: row)), try await store.operation(id) == raw else { throw SyncError.changed }
        let latest = try await source.maintenance()
        guard latest.matches(report), latest.completeScan, provider.epoch == plan.epoch else { throw SyncError.changed }
        try Task.checkCancellation()
        if remote { try await provider.require(plan, removed: log.confirmed) }
    }

    func preview() async throws -> Plan {
        guard !provider.busy else { throw SyncError.busy }
        provider.busy = true
        defer { provider.busy = false }
        offered = nil
        provider.epoch = UUID()
        try await load()
        let report = try await source.maintenance()
        guard !log.open, log.pending == nil, let row = report.rows.first(where: { $0.id == id }),
            log.confirmed.isEmpty || log.attempts.first?.original == row.members
        else { throw SyncError.invalid }
        let plan = Plan(
            token: UUID(), scope: report.namespace, row: row, original: row.members,
            targets: Array(row.members.dropFirst(log.confirmed.count)), days: report.days,
            generation: report.generation, revision: report.revision, epoch: provider.epoch)
        try await validate(plan)
        offered = plan
        return plan
    }

    func confirm(_ plan: Plan) async throws {
        guard !provider.busy, offered == plan else { throw SyncError.invalid }
        offered = nil
        provider.busy = true
        defer { provider.busy = false }
        try await validate(plan)
        log.attempts.append(plan)
        log.outcomes[plan.token] = Array(repeating: .undispatched, count: plan.targets.count)
        log.open = true
        try await save()
        try provider.checkpoint(.intent)
        for (index, target) in plan.targets.enumerated() {
            try await validate(plan, remote: index > 0)
            log.pending = target
            log.outcomes[plan.token]?[index] = .pending
            try await save()
            try provider.checkpoint(.pending)
            try await validate(plan, remote: false)
            let request = try ConditionalRemoval(target, plan: plan)
            let removed = try await source.dispatch(plan) { [self] in
                try Task.checkCancellation()
                guard provider.epoch == plan.epoch else { throw SyncError.changed }
                try await provider.require(plan, removed: log.confirmed)
                return try await provider.remove(request, plan: plan, removed: log.confirmed)
            }
            guard removed else {
                log.outcomes[plan.token]?[index] = .failed
                log.pending = nil
                log.open = false
                try await save()
                return
            }
            try provider.checkpoint(.response(index))
            guard provider.proved(target, token: plan.token) else { throw SyncError.changed }
            log.outcomes[plan.token]?[index] = .removed
            log.confirmed.append(target)
            log.pending = nil
            try await save()
            try provider.checkpoint(.recorded)
            if Task.isCancelled {
                if index + 1 < plan.targets.count { log.outcomes[plan.token]?[index + 1] = .cancelled }
                log.open = false
                try await save()
                return
            }

        }
        log.open = false
        try await save()
    }

    func reconcile() async throws {
        guard !provider.busy else { throw SyncError.busy }
        provider.busy = true
        defer { provider.busy = false }
        offered = nil
        provider.epoch = UUID()
        try await load()
        guard log.open, let plan = log.attempts.last else { return }
        let history = try await source.maintenance()
        guard plan.row.id == id, history.namespace == plan.scope, plan.original == plan.row.members,
              history.rows.contains(where: { $0.id == id && $0.members == plan.original }),
              provider.authorized, provider.authoritative, provider.scope == plan.scope else { throw SyncError.authorization }
        if let pending = log.pending {
            guard let index = plan.targets.firstIndex(of: pending), log.outcomes[plan.token]?[index] == .pending
            else { throw SyncError.invalid }
            if provider.proved(pending, token: plan.token) {
                log.confirmed.append(pending)
                log.outcomes[plan.token]?[index] = .removed
            } else if try await provider.present(pending) {
                log.outcomes[plan.token]?[index] = .present
            } else {
                throw ActionBlock.unknown
            }
        }
        log.pending = nil
        log.open = false
        try await save()
    }
}

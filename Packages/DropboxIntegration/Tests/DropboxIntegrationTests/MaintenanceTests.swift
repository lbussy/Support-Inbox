import Foundation
import IntakePersistence
import IntakeSecurity
import Testing

@testable import DropboxIntegration

// No protocol adapter to Dropbox. The entire authority lives in this test target.
@MainActor private final class Authority {
    enum Upload { case unknown, usable, pending, closed }
    var upload = Upload.unknown
    var conditional = true
    var conflict = false
    var authoritative = true
    var authorized = true
    var scope: String
    var objects: [Entry]
    var receipts: [UUID: [Entry]] = [:]
    var busy = false
    var epoch = UUID()
    init(_ scope: String, _ objects: [Entry]) {
        self.scope = scope
        self.objects = objects
    }

    func require(_ plan: Plan, removed: [Entry]) throws {
        guard authorized, authoritative, conditional, !conflict, upload == .closed, scope == plan.scope,
            objects == Array(plan.original.dropFirst(removed.count)),
            removed == Array(plan.original.prefix(removed.count)),
            !objects.isEmpty
        else { throw SyncError.changed }
    }

    func remove(_ target: Entry, plan: Plan, removed: [Entry]) throws {
        try require(plan, removed: removed)
        guard target == objects.first, plan.targets.contains(target) else { throw SyncError.changed }
        objects.removeFirst()
        receipts[plan.token, default: []].append(target)
    }
}

private struct Plan: Codable, Equatable {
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

private struct Journal: Codable {
    enum Outcome: String, Codable { case pending, removed, failed, present, cancelled, undispatched }
    var outcomes = [UUID: [Outcome]]()
    var attempts = [Plan]()
    var pending: Entry?
    var confirmed = [Entry]()
    var open = false
    var credit: Int { confirmed.reduce(0) { $0 + ($1.size ?? 0) } }
    var liability: Int { (attempts.first?.proposed ?? 0) - credit }
}

@MainActor private final class Cleanup {
    enum Fault { case none, before, dispatched, lost, lostSecond, between, cancel, drift, failure }
    let provider: Authority
    let source: Discovery
    let store: Coordinator
    let id: UUID
    var offered: Plan?
    var raw = Data()
    var log = Journal()
    init(_ provider: Authority, _ source: Discovery, _ store: Coordinator, _ id: UUID) {
        self.provider = provider
        self.source = source
        self.store = store
        self.id = id
        provider.epoch = UUID()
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

    func validate(_ plan: Plan) async throws {
        let row = plan.row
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
        // A partial listing can only support recovery with an operation-bound removal receipt.
        if !log.confirmed.isEmpty {
            guard log.confirmed.enumerated().allSatisfy({ index, member in
                member == plan.original[index] && log.attempts.contains { provider.receipts[$0.token]?.contains(member) == true }
            }) else { throw SyncError.changed }
        }
        guard !report.rows.contains(where: { other in
            other.id != row.id && other.held && other.members.contains(where: plan.original.contains)
        }) else { throw SyncError.changed }
        try Task.checkCancellation()
        try provider.require(plan, removed: log.confirmed)
    }

    func preview() async throws -> Plan {
        guard !provider.busy else { throw SyncError.busy }
        provider.busy = true
        defer { provider.busy = false }
        offered = nil
        try await load()
        let report = try await source.maintenance()
        guard !log.open, let row = report.rows.first(where: { $0.id == id }),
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

    func confirm(_ plan: Plan, fault: Fault = .none) async throws {
        guard !provider.busy, offered == plan else { throw SyncError.invalid }
        offered = nil
        provider.busy = true
        defer { provider.busy = false }
        try await validate(plan)
        log.attempts.append(plan)
        log.outcomes[plan.token] = Array(repeating: .undispatched, count: plan.targets.count)
        log.open = true
        try await save()
        if fault == .before { return }
        for (index, target) in plan.targets.enumerated() {
            try await validate(plan)
            log.pending = target
            log.outcomes[plan.token]?[index] = .pending
            try await save()
            if fault == .dispatched { return }
            if fault == .failure {
                log.outcomes[plan.token]?[index] = .failed
                log.pending = nil
                log.open = false
                try await save()
                return
            }
            try await validate(plan)
            try provider.remove(target, plan: plan, removed: log.confirmed)
            if fault == .lost || (fault == .lostSecond && index == 1) { return }
            log.outcomes[plan.token]?[index] = .removed
            log.confirmed.append(target)
            log.pending = nil
            try await save()
            if fault == .between { return }
            if fault == .cancel {
                if index + 1 < plan.targets.count { log.outcomes[plan.token]?[index + 1] = .cancelled }
                log.open = false
                try await save()
                return
            }
            if fault == .drift, !provider.objects.isEmpty { provider.objects[0].revision = "replacement" }
        }
        log.open = false
        try await save()
    }

    func reconcile() async throws {
        guard !provider.busy else { throw SyncError.busy }
        provider.busy = true
        defer { provider.busy = false }
        offered = nil
        try await load()
        guard log.open, let plan = log.attempts.last else { return }
        guard provider.authorized, provider.authoritative, provider.scope == plan.scope else { throw SyncError.authorization }
        if let pending = log.pending {
            guard let index = plan.targets.firstIndex(of: pending), log.outcomes[plan.token]?[index] == .pending
            else { throw SyncError.invalid }
            if provider.receipts[plan.token]?.contains(pending) == true {
                log.confirmed.append(pending)
                log.outcomes[plan.token]?[index] = .removed
            } else if provider.objects.contains(pending) {
                log.outcomes[plan.token]?[index] = .present
            } else {
                throw SyncError.changed
            }
        }
        log.pending = nil
        log.open = false
        try await save()
    }
}

private func entries(_ prefix: String = "42") -> [Entry] {
    let stem = "/Incoming/" + prefix + "-" + UUID().uuidString.lowercased()
    return [".receipt.json", ".tar.gz.age"].map { suffix in
        let path = stem + suffix
        let bytes = SampleProvider.bytes(path)
        return Entry(
            tag: "file", path: path, id: "id:" + UUID().uuidString, revision: "1",
            hash: Fingerprint.calculate(bytes).dropbox, size: bytes.count)
    }
}

@Test @MainActor private func recoveryMatrix() async throws {
    for fault in [Cleanup.Fault.none, .before, .dispatched, .lost, .lostSecond, .between, .cancel, .drift, .failure] {
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try Coordinator(root: root)
        let mock = try Mock()
        let source = Discovery(provider: mock, store: store)
        let files = entries()
        await mock.add(files, "1")
        _ = await source.sync(.wsprrypi)
        let item = try #require(try await source.candidates().first)
        let provider = Authority(mock.binding.namespace, files)
        let service = Cleanup(provider, source, store, item.id)
        func change(_ action: ReviewAction) async throws {
            try await source.decide(item, action, report: source.maintenance())
        }
        try await change(.archive)
        try await change(.reject)
        for state in [Authority.Upload.unknown, .usable, .pending] {
            provider.upload = state
            do {
                _ = try await service.preview()
                Issue.record("unsafe link")
            } catch {}
        }
        provider.upload = .closed
        if fault == .none {
            for drift in 0..<8 {
                let preview = try await service.preview()
                switch drift {
                case 0: provider.scope = "other project or account"
                case 1: provider.conditional = false
                case 2: provider.authoritative = false
                case 3: provider.conflict = true
                case 4: try await change(.reopen); try await change(.reject)
                case 5: try await change(.interval(30)); try await change(.interval(90))
                case 6: await mock.add(files,"refresh"); _ = await source.sync(.wsprrypi)
                default: provider.epoch = UUID()
                }
                do { try await service.confirm(preview); Issue.record("drift ignored") } catch {}
                #expect(provider.objects == files)
                provider.scope = mock.binding.namespace
                provider.conditional = true
                provider.authoritative = true
                provider.conflict = false
            }
        }
        let old = try await service.preview()
        try await change(.hold)
        do {
            try await service.confirm(old)
            Issue.record("hold ignored")
        } catch {}
        try await change(.release)
        let plan = try await service.preview()
        do { try await service.confirm(plan, fault: fault) } catch { if fault != .drift { throw error } }
        do {
            try await service.confirm(plan)
            Issue.record("replay")
        } catch {}
        if fault == .lost {
            let backup = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: backup) }
            try await store.backup(to: backup)
            let restored = try Coordinator(root: backup)
            let recovery = Cleanup(provider, Discovery(provider: mock, store: restored), restored, item.id)
            do { try await recovery.confirm(plan); Issue.record("restored confirmation") } catch {}
            do { _ = try await recovery.preview(); Issue.record("pending operation") } catch {}
            try await recovery.reconcile()
            try await recovery.reconcile()
            #expect(recovery.log.confirmed == [files[0]])
            #expect(provider.objects == [files[1]])
        }
        let restart = Cleanup(provider, source, store, item.id)
        try await restart.load()
        if fault == .lostSecond {
            #expect(restart.log.confirmed == [files[0]])
            #expect(restart.log.liability == files[1].size)
        }
        if fault == .lost {
            #expect(restart.log.credit == 0)
            provider.authorized = false
            do {
                try await restart.reconcile()
                Issue.record("authorization ignored")
            } catch {}
            provider.authorized = true
            let receipts = provider.receipts
            provider.receipts = [:]
            do { try await restart.reconcile(); Issue.record("unbound absence") } catch {}
            provider.receipts = receipts
            await mock.add([Entry(tag: "deleted",path:files[0].path)],"partial")
            _ = await source.sync(.wsprrypi)
        }
        try await restart.reconcile()
        try await restart.reconcile()
        #expect(restart.log.credit + restart.log.liability == plan.proposed)
        if fault == .drift {
            do {
                _ = try await restart.preview()
                Issue.record("replacement targeted")
            } catch {}
            #expect(provider.objects.count == 1)
        } else {
            if !provider.objects.isEmpty {
                let fresh = try await restart.preview()
                #expect(fresh.targets == provider.objects)
                try await restart.confirm(fresh)
            }
            #expect(restart.log.credit == plan.proposed)
            #expect(provider.objects.isEmpty)
        }
    }
}

@Test func archiveAfterDisappearanceAndRestore() async throws {
    try await fixture { root, mock in
        let backup = root.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: backup) }
        let files = entries()
        func seed() async throws -> DirectCandidate {
            let store = try Coordinator(root: root)
            let source = Discovery(provider: mock, store: store, now: { 100 })
            await mock.add([files[0]], "a")
            _ = await source.sync(.wsprrypi)
            let partial = try #require(try await source.maintenance().rows.first)
            #expect(partial.details.count == 1)
            #expect(partial.review(at: 100 + 14 * 86400 - 1, days: 90).hasPrefix("Retain"))
            #expect(partial.review(at: 100 + 14 * 86400, days: 90).hasPrefix("Review due"))
            #expect(partial.review(at: 99, days: 90).hasPrefix("Manual"))
            await mock.add([files[1]] + entries("anonymous") + entries("anonymous"), "b")
            _ = await source.sync(.wsprrypi)
            await mock.add([], "c")
            _ = await source.sync(.wsprrypi)
            let item = try #require(try await source.candidates().first { $0.issue != nil })
            let report = try await source.maintenance()
            let used = try await store.usage().stored
            try await source.decide(item, .archive, report: report)
            #expect(try await store.usage().stored == used)
            await #expect(throws: SyncError.changed) { try await source.decide(item, .reject, report: report) }
            try await source.decide(item, .interval(30), report: source.maintenance())
            try await source.decide(item, .resolve, report: source.maintenance())
            let after = try await source.maintenance()
            #expect(after.days == 30)
            #expect(after.rows.filter { $0.complete && $0.decision == .active }.count == 2)
            let row = try #require(after.rows.first { $0.id == item.id })
            #expect(row.review(at: 100 + 30 * 86400, days: after.days).hasPrefix("Review due"))
            try await source.decide(item, .reopen, report: after)
            await mock.add(files.map { Entry(tag: "deleted", path: $0.path) }, "gone")
            _ = await source.sync(.wsprrypi)
            await #expect(throws: SyncError.changed) { try await source.snapshot(item) }
            try await store.backup(to: backup)
            return item
        }
        let item = try await seed()
        for location in [root, backup] {
            let source = try Discovery(provider: mock, store: Coordinator(root: location))
            let copy = try await source.snapshot(item, retained: true)
            #expect(copy.receipt == SampleProvider.bytes(files[0].path))
            #expect(copy.cipher == SampleProvider.bytes(files[1].path))
            let row = try #require(try await source.maintenance().rows.first { $0.id == item.id })
            #expect(row.decision == .active && row.archived && !row.current)
            try await source.inspected(item, copy: copy, result: nil)
            await #expect(throws: SyncError.changed) { try await source.snapshot(item, retained: true) }
        }
    }
}

func retainedRedemption(_ proof: InvitationRecord, receipt: Data, stem: String) async throws {
    try await fixture { root, mock in
        let name = "/Incoming/anonymous-" + stem
        let path = name + ".receipt.json"
        await mock.serve(path, receipt)
        let cipher = SampleProvider.bytes(name + ".tar.gz.age")
        let files = [(path, receipt), (name + ".tar.gz.age", cipher)].map { path, bytes in
            Entry(
                tag: "file", path: path, id: "id:" + UUID().uuidString, revision: "1",
                hash: Fingerprint.calculate(bytes).dropbox, size: bytes.count)
        }
        await mock.add(files, "pin")
        func seed() async throws -> DirectCandidate {
            let source = try Discovery(provider: mock, store: Coordinator(root: root))
            _ = await source.sync(.wsprrypi)
            let item = try #require(try await source.candidates().first)
            let report = try await source.maintenance()
            await #expect(throws: SyncError.changed) { try await source.decide(item, .archive, report: report) }
            try await source.bind(item, proof: proof, copy: source.snapshot(item))
            try await source.decide(item, .archive, report: source.maintenance())
            await mock.add(files.map { Entry(tag: "deleted", path: $0.path) }, "removed")
            _ = await source.sync(.wsprrypi)
            return item
        }
        let item = try await seed()
        let source = try Discovery(provider: mock, store: Coordinator(root: root))
        let copy = try await source.snapshot(item, retained: true)
        #expect(copy.invitationID == UUID(uuidString: proof.id))
        #expect(copy.issue == nil && copy.cipher == cipher && copy.receipt == receipt)
        let incoming = root.appendingPathComponent("Incoming")
        let file = try #require(
            try FileManager.default.contentsOfDirectory(at: incoming, includingPropertiesForKeys: nil).first)
        let bytes = try Data(contentsOf: file)
        try Data(repeating: 0, count: bytes.count).write(to: file)
        await #expect(throws: SyncError.changed) { try await source.snapshot(item, retained: true) }
    }
}

@Test func incompletePageKeepsFirstObservation() async throws {
    try await fixture { root, mock in
        let store = try Coordinator(root: root)
        let first = Discovery(provider: mock, store: store, now: { 100 })
        let files = entries()
        await mock.add([files[0]], "first", more: true)
        await mock.fail(.offline)
        #expect(await first.sync(.wsprrypi) == .offline)
        let report = try await first.maintenance()
        #expect(!report.completeScan && report.rows.count == 1)
        let next = Discovery(provider: mock, store: store, now: { 100 + 14 * 86400 })
        await mock.add([], "last")
        _ = await next.sync(.wsprrypi)
        let after = try await next.maintenance()
        #expect(after.rows.first?.first == 100 && after.attention == 1)
        #expect(after.rows.first?.id == report.rows.first?.id)
        let other = try Mock(.intake, client: "different")
        let changed = Discovery(provider: other, store: store)
        await #expect(throws: SyncError.invalid) { try await changed.maintenance() }
    }
}

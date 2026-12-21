import Foundation
import IntakePersistence
import IntakeSecurity
import Testing

@testable import DropboxIntegration

// No protocol adapter to Dropbox. The entire authority lives in this test target.
@MainActor private final class Authority: RemovalAuthority {
    enum Fault { case none, before, dispatched, lost, lostSecond, between, cancel, drift, failure }
    var fault = Fault.none
    struct Interrupted: Error {}
    func checkpoint(_ point: RemovalBoundary) throws {
        switch (point, fault) {
        case (.intent,.before), (.pending,.dispatched), (.response(0),.lost), (.response(1),.lostSecond),
             (.recorded,.between), (.recorded,.cancel): throw Interrupted()
        case (.recorded,.drift) where !objects.isEmpty: objects[0].revision = "replacement"
        default: break
        }
    }
    func proved(_ target: Entry, token: UUID) -> Bool { receipts[token]?.contains(target) == true }
    func present(_ target: Entry) -> Bool { objects.contains(target) }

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

    func remove(_ request: ConditionalRemoval, plan: Plan, removed: [Entry]) throws -> Bool {
        let target = request.target
        #expect(request.endpoint == "/2/files/delete_v2")
        let fields = try JSONDecoder().decode([String:String].self, from:request.body)
        #expect(fields == ["path": target.path, "parent_rev":target.revision!])
        if fault == .failure { return false }
        try require(plan, removed: removed)
        guard target == objects.first, plan.targets.contains(target) else { throw SyncError.changed }
        objects.removeFirst()
        receipts[plan.token, default: []].append(target)
        return true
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
    for fault in [Authority.Fault.none, .before, .dispatched, .lost, .lostSecond, .between, .cancel, .drift, .failure] {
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
        provider.fault = fault
        do { try await service.confirm(plan) } catch is Authority.Interrupted {} catch { if fault != .drift { throw error } }
        provider.fault = .none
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
            #expect(partial.members.count == 1 && !partial.complete && partial.first == 100)
            await mock.add([files[1]] + entries("anonymous") + entries("anonymous"), "b")
            _ = await source.sync(.wsprrypi)
            await mock.add([], "c")
            _ = await source.sync(.wsprrypi)
            let item = try #require(try await source.candidates().first { $0.issue != nil })
            let report = try await source.maintenance()
            let active = try #require(report.rows.first { $0.id == item.id })
            #expect(!active.archived && active.decision == .active && active.check == .unchecked)
            _ = try await commandSequence(source, item, files, files.map { SampleProvider.bytes($0.path) })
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
            #expect(row.archived && row.resolved == 100)
            try await source.decide(item, .reopen, report: after)
            let token = try await commandSequence(source,item,files,files.map { SampleProvider.bytes($0.path) })
            await mock.add(files.map { Entry(tag: "deleted", path: $0.path) }, "gone")
            _ = await source.sync(.wsprrypi)
            await #expect(throws: SyncError.changed) { try await source.snapshot(item) }
            #expect(try await source.maintenance().resolve(token) == item.id)
            try await source.decide(item,.reopen,report:source.maintenance())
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
            let token = try await commandSequence(source,item,files,[receipt,cipher])
            await mock.add(files.map { Entry(tag: "deleted", path: $0.path) }, "removed")
            _ = await source.sync(.wsprrypi)
            #expect(try await source.maintenance().resolve(token) == item.id)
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
        #expect(after.rows.first?.first == 100 && after.rows.first?.last == 100 + 14 * 86400)
        #expect(after.rows.first?.id == report.rows.first?.id)
        let other = try Mock(.intake, client: "different")
        let changed = Discovery(provider: other, store: store)
        await #expect(throws: SyncError.invalid) { try await changed.maintenance() }
    }
}

private struct LocalProof: SyncProvenance {
    let original: SyncFolder
    func verify(_ folder: SyncFolder, scope: String, members: [Entry]) throws {
        guard folder == original, folder.namespace == scope, members.count == 2 else { throw ActionBlock.provenance }
    }
}

@Test func strictSubmissionURL() {
    let prefix = "support-inbox://submission/"
    let key = String(repeating: "a", count: 64)
    #expect(SubmissionLinkToken(prefix+key) != nil)
    for bad in ["", prefix, prefix+key.uppercased(), prefix+key+"?", prefix+key+"#x", prefix+key+"/delete",
                prefix+"../"+key, prefix+"%61"+key.dropFirst(), "support-inbox://u@submission/"+key,
                "support-inbox://submission:80/"+key, "file://submission/"+key, prefix+key+"\n",
                prefix+String(repeating:"a",count:8000)] {
        #expect(SubmissionLinkToken(bad) == nil)
    }
}

@MainActor private func commandSequence(_ source: Discovery, _ item: DirectCandidate,
                                        _ files: [Entry], _ bytes: [Data]) async throws -> SubmissionLinkToken {
    let report = try await source.maintenance()
    let parent = URL(fileURLWithPath:"/private/tmp").appendingPathComponent(UUID().uuidString)
    let folder = parent.appendingPathComponent("Incoming #1 % ? café")
    let fm = FileManager.default
    try fm.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
    defer { try? fm.removeItem(at:parent) }
    let mapping = try SyncFolder(folder,namespace:report.namespace)
    let action = SubmissionActions(source:source,proof:ChosenFolder())
    let live = SubmissionActions(source:source)
    let token = try report.link(for: item.id)
    #expect(try report.resolve(token) == item.id)
    let urls = files.map { folder.appendingPathComponent(String($0.path.dropFirst("/Incoming/".count))) }
    var clipboard = "unchanged"
    func copy(_ folder: SyncFolder?, valid: Bool = true) async throws {
        try await action.copy(item.id, report: report, folder: folder, valid: { valid }) {
            clipboard = $0
            return true
        }
    }
    await #expect(throws: (any Error).self) { try await copy(mapping) }
    for (url,data) in zip(urls,bytes) { try data.write(to:url) }
    await #expect(throws: (any Error).self) { try await copy(nil) }
    await #expect(throws: (any Error).self) { try await copy(mapping, valid: false) }
    #expect(clipboard == "unchanged")
    try await copy(mapping)
    let fileLink = try #require(URL(string: clipboard))
    #expect(clipboard.hasPrefix("file:///") && !clipboard.contains(" "))
    #expect(fileLink.fragment == nil && fileLink.query == nil)
    #expect(fileLink.path == urls[1].path && fileLink.path.hasSuffix(".tar.gz.age"))
    #expect(try Data(contentsOf: fileLink) == bytes[1])
    clipboard = "unchanged"
    var probe = LocalFileProbe()
    func needsCheck() -> Bool { probe.needsCheck(item.id, report: report, folder: mapping) }
    #expect(needsCheck())
    #expect(!needsCheck())
    var selected = [URL]()
    func reveal(_ commands: SubmissionActions, _ candidate: SyncFolder) async throws {
        try await commands.reveal(item.id,report:report,folder:candidate,valid:{true}) { selected += $0 }
    }
    func denied(_ commands: SubmissionActions, _ candidate: SyncFolder) async {
        do { try await reveal(commands,candidate); Issue.record("unexpected reveal") } catch {}
        #expect(selected.isEmpty)
    }
    try await reveal(action,mapping)
    #expect(selected.map(\.path) == urls.map(\.path))
    selected = []
    await denied(live,mapping)
    let clone = parent.appendingPathComponent("copy/Incoming")
    try fm.createDirectory(at:clone.deletingLastPathComponent(),withIntermediateDirectories:true)
    try fm.copyItem(at:folder,to:clone)
    await denied(SubmissionActions(source:source,proof:LocalProof(original:mapping)),try SyncFolder(clone,namespace:report.namespace))
    await denied(action,try SyncFolder(folder,namespace:"foreign"))
    let alias = parent.appendingPathComponent("alias")
    try fm.createSymbolicLink(at:alias,withDestinationURL:parent)
    #expect(throws:ActionBlock.self) { try SyncFolder(alias.appendingPathComponent("Incoming"),namespace:report.namespace) }
    let other = parent.appendingPathComponent("other")
    try fm.moveItem(at:urls[0],to:other)
    await denied(action,mapping)
    try fm.createSymbolicLink(at:urls[0],withDestinationURL:other)
    await denied(action,mapping)
    try fm.removeItem(at:urls[0])
    try fm.linkItem(at:other,to:urls[0])
    await denied(action,mapping)
    try fm.removeItem(at:urls[0])
    try Data(repeating:0,count:bytes[0].count).write(to:urls[0])
    await denied(action,mapping)
    await #expect(throws: (any Error).self) { try await copy(mapping) }
    #expect(clipboard == "unchanged")
    try bytes[0].write(to:urls[0])
    let snapshot = try FinderSelection.inspect(mapping,row:try #require(report.rows.first { $0.id == item.id }),
        scope:report.namespace,proof:LocalProof(original:mapping))
    try bytes[0].write(to:urls[0],options:.atomic)
    #expect(throws:ActionBlock.self) { try snapshot.recheck() }
    #expect(needsCheck())
    let pair = try await action.localSelection(item.id, report: report, folder: mapping)
    #expect(pair.available(in: mapping, for: item.id) && pair.canTrash)
    #expect(!pair.available(in: nil, for: item.id))
    #expect(!pair.available(in: mapping, for: UUID()))
    try bytes[0].write(to: urls[0], options: .atomic)
    #expect(throws: ActionBlock.self) { try pair.move { _ in Issue.record("stale target") } }
    try fm.removeItem(at: other)
    let fresh = try await action.localSelection(item.id, report: report, folder: mapping)
    do {
        try fresh.move { url in
            try fm.moveItem(at: url, to: other)
            try bytes[1].write(to: urls[1], options: .atomic)
        }
        Issue.record("replacement moved")
    } catch ActionBlock.partial {}
    #expect(fm.fileExists(atPath: urls[1].path))
    await denied(action,mapping)
    try fm.moveItem(at: other, to: urls[0])
    try fm.setAttributes([.immutable: true], ofItemAtPath: urls[1].path)
    let locked = try await action.localSelection(item.id, report: report, folder: mapping)
    #expect(locked.available(in: mapping, for: item.id) && !locked.canTrash)
    #expect(throws: ActionBlock.self) { try locked.move { _ in Issue.record("locked member") } }
    try fm.setAttributes([.immutable: false], ofItemAtPath: urls[1].path)
    let ready = try await action.localSelection(item.id, report: report, folder: mapping)
    try ready.move { try fm.moveItem(at: $0, to: parent.appendingPathComponent($0.lastPathComponent)) }
    #expect(!ready.available(in: mapping, for: item.id))
    #expect(urls.allSatisfy { !fm.fileExists(atPath: $0.path) })
    return token
}

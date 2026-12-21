import Foundation
import IntakePersistence
import IntakeSecurity
import Testing
@testable import DropboxIntegration

private let project = Project.wsprrypi
private let receipt = SampleProvider.sample(project, receipt: true)
private let file = SampleProvider.sample(project, receipt: false)
private let submission = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
private let complete = SyncStatus.current(downloaded: 1, unmatched: 0)

actor Mock: Provider {
    let binding: ReaderBinding
    init(_ environment: IntakeEnvironment = .intake, client: String = "mock") throws {
        binding = try ReaderBinding(project: project, environment: environment, client: client,
                                    account: "offline", folderID: "fixture")
    }
    var expectedRoot = IntakeEnvironment.intake.root
    func expectRoot(_ value: String) { expectedRoot = value }
    var events: [Result<Page, SyncError>] = []
    var cursors: [String?] = []
    var downloads = 0
    var corrupt = false
    var fixtures = [String: Data]()
    func serve(_ path: String, _ bytes: Data) { fixtures[path] = bytes }
    var interruption: SyncError?
    func interrupt(_ error: SyncError?) { interruption = error }

    func add(_ entries: [Entry], _ cursor: String, more: Bool = false) {
        events.append(.success(Page(entries: entries, cursor: cursor, has_more: more)))
    }
    func fail(_ error: SyncError) { events.append(.failure(error)) }
    func damage() { corrupt = true }
    func page(root: String, cursor: String?) throws -> Page {
        guard root == expectedRoot, !events.isEmpty else { throw SyncError.invalid }
        cursors.append(cursor)
        return try events.removeFirst().get()
    }
    func download(_ object: ProviderObject) throws -> Data {
        downloads += 1
        if object.role == .ciphertext, let interruption { throw interruption }
        if corrupt { return Data(repeating: 1, count: object.size) }
        return fixtures[object.path] ?? SampleProvider.bytes(object.path)
    }
}

func fixture(_ work: (URL, Mock) async throws -> Void) async throws {
    let root = URL(fileURLWithPath: "/private/tmp").appendingPathComponent("si-sync-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try await work(root, Mock())
}

@Test func interruptedEnumerationAndReplay() async throws {
    try await fixture { root, mock in
        await mock.add([receipt], "one", more: true)
        await mock.fail(.offline)
        func first() async throws {
            let source = try Discovery(provider: mock, store: Coordinator(root: root))
            #expect(await source.sync(project) == .offline)
        }
        try await first()
        let store = try Coordinator(root: root)
        let source = Discovery(provider: mock, store: store)
        await mock.add([file], "two")
        #expect(await source.sync(project) == complete)
        #expect(await mock.cursors == [nil, "one", "one"])
        let (item, _) = try await source.evidence(project: project, submission: submission)
        await mock.add([file, receipt], "three")
        #expect(await source.sync(project) == complete)
        await mock.fail(.reset)
        await mock.add([file, receipt], "new")
        #expect(await source.sync(project) == complete)
        #expect(await mock.downloads == 2)
        try await store.openDownloaded(item).close()
        var revised = receipt
        revised.revision = "b2"
        await mock.add([revised], "next")
        #expect(await source.sync(project) == complete)
        await #expect(throws: StoreError.invalidTransition) { try await store.openDownloaded(item).close() }
        let (changed, _) = try await source.evidence(project: project, submission: submission)
        #expect(changed.revision > item.revision)
        await mock.add([Entry(tag: "deleted", path: IntakeEnvironment.intake.root + "/" + SampleProvider.folder)], "last")
        #expect(await source.sync(project) == .current(downloaded: 0, unmatched: 0))
        await #expect(throws: StoreError.invalidTransition) { try await store.openDownloaded(changed).close() }
    }
}

@Test func splitMoveAndRename() async throws {
    try await fixture { root, mock in
        let store = try Coordinator(root: root)
        let source = Discovery(provider: mock, store: store)
        await mock.add([receipt, file], "one")
        #expect(await source.sync(project) == complete)
        let (item, _) = try await source.evidence(project: project, submission: submission)
        await mock.add([Entry(tag: "deleted", path: file.path)], "two", more: true)
        await mock.fail(.offline)
        #expect(await source.sync(project) == .offline)
        await #expect(throws: StoreError.invalidTransition) { try await store.openDownloaded(item).close() }
        await mock.add([file], "three")
        #expect(await source.sync(project) == complete)
        #expect(await mock.downloads == 2)
        let moved = Entry(tag: "file", path: file.path + ".zip", id: file.id, revision: file.revision,
                      hash: file.hash, size: file.size)
        await mock.add([moved], "four")
        #expect(await source.sync(project) == .review)
        await #expect(throws: StoreError.invalidTransition) { try await store.openDownloaded(item).close() }
        #expect(await mock.downloads == 2)
    }
}

@Test func missingFolderAndReconciliation() async throws {
    try await fixture { root, mock in
        let store = try Coordinator(root: root)
        let source = Discovery(provider: mock, store: store)
        await mock.add([file], "1")
        #expect(await source.sync(project) == .current(downloaded: 0, unmatched: 1))
        await mock.add([receipt], "2")
        #expect(await source.sync(project) == complete)
        let (item, _) = try await source.evidence(project: project, submission: submission)
        await mock.fail(.missing)
        #expect(await source.sync(project) == .missing)
        await #expect(throws: StoreError.invalidTransition) { try await store.openDownloaded(item).close() }
        await mock.add([], "3")
        #expect(await source.sync(project) == .current(downloaded: 0, unmatched: 0))
        await #expect(throws: StoreError.invalidTransition) { try await store.openDownloaded(item).close() }
        let cursors = await mock.cursors
        #expect(cursors == [nil, "1", "2", nil])
    }
}

@Test func rejectedPageFencesPriorEvidenceAcrossRestart() async throws {
    try await fixture { root, mock in
        func ingest() async throws {
            let source = try Discovery(provider: mock, store: Coordinator(root: root))
            await mock.add([receipt, file], "previous")
            #expect(await source.sync(project) == complete)
            await mock.add([Entry(tag: "deleted", path: file.path),
                            SampleProvider.sample(.qrssmac, receipt: true)], "rejected")
            #expect(await source.sync(project) == .review)
        }
        try await ingest()
        let source = try Discovery(provider: mock, store: Coordinator(root: root))
        await #expect(throws: SyncError.changed) {
            _ = try await source.evidence(project: project, submission: submission)
        }
        await mock.add([Entry(tag: "deleted", path: file.path)], "corrected")
        #expect(await source.sync(project) == .current(downloaded: 0, unmatched: 1))
        #expect(await mock.cursors == [nil, "previous", "previous"])
        await #expect(throws: SyncError.changed) {
            _ = try await source.evidence(project: project, submission: submission)
        }
    }
}

@Test func registrationSwapCannotResumeCursor() async throws {
    try await fixture { root, mock in
        let store = try Coordinator(root: root)
        await mock.add([receipt], "first")
        let source = Discovery(provider: mock, store: store)
        #expect(await source.sync(project) == .current(downloaded: 0, unmatched: 1))
        let other = try Mock(client: "replacement")
        let swapped = Discovery(provider: other, store: store)
        #expect(await swapped.sync(project) == .review)
        #expect(await other.cursors.isEmpty)
        #expect(try await store.dropboxPage(project).generation == 1)
        await mock.add([file], "second")
        #expect(await source.sync(project) == complete)
    }
}

@Test func samplesRouteIdenticalRootsIndependently() async throws {
    try await fixture { root, _ in
        let source = try Discovery.simulation(root: root)
        #expect(await source.sync(.wsprrypi) == complete)
        #expect(await source.sync(.qrssmac) == .current(downloaded: 0, unmatched: 1))
        #expect(await source.sync(.wsprrypi) == complete)
    }
}

@Test func limitsAndWrongHash() async throws {
    try await fixture { root, mock in
        let store = try Coordinator(root: root)
        let source = Discovery(provider: mock, store: store)
        var large = file
        large.size = 25 * 1024 * 1024 + 1
        await mock.add([large, receipt], "a")
        #expect(await source.sync(project) == .review)
        await mock.add([SampleProvider.sample(.qrssmac, receipt: true)], "b")
        #expect(await source.sync(project) == .review)
        #expect(try await store.dropboxPage(project).generation == 1)
        #expect(await mock.downloads == 0)
        await mock.damage()
        await mock.add([file], "c")
        #expect(await source.sync(project) == .retry)
        #expect(try await store.usage().stored == 0)
        await #expect(throws: StoreError.invalidTransition) { _ = try await source.evidence(project: project, submission: submission) }
        await mock.fail(.authorization)
        #expect(await source.sync(project) == .authorization)
        await mock.fail(.throttled)
        #expect(await source.sync(project) == .retry)
    }
}

@Test func interruptedDownloadResumesAcrossRestart() async throws {
    try await fixture { root, mock in
        func interrupted() async throws {
            let source = try Discovery(provider: mock, store: Coordinator(root: root))
            await mock.add([receipt, file], "initial")
            for _ in 0..<5 {
                await mock.interrupt(.offline)
                #expect(await source.sync(project) == .offline)
                await mock.add([], "next")
            }
            await mock.interrupt(.authorization)
            #expect(await source.sync(project) == .authorization)
        }
        try await interrupted()
        await mock.interrupt(nil)
        await mock.add([], "final")
        let store = try Coordinator(root: root)
        let source = Discovery(provider: mock, store: store)
        #expect(await source.sync(project) == complete)
        #expect(await mock.downloads == 8)
        #expect(try await store.usage().reserved == 0)
        let (item, _) = try await source.evidence(project: project, submission: submission)
        #expect(try await store.snapshot(store.admit(item)).verification == "unchecked")
    }
}

@Test func boundedPagesAndCAS() async throws {
    try await fixture { root, mock in
        let store = try Coordinator(root: root)
        let source = Discovery(provider: mock, store: store)
        for i in 0..<8 { await mock.add([receipt], String(i), more: true) }
        #expect(await source.sync(project) == .more)
        await #expect(throws: StoreError.conflict) {
            try await store.recordDropboxPage(project, after: 0, inventory: Data([1]), rebuilding: false, stale: [])
        }
        await mock.add([file], "8")
        #expect(await source.sync(project) == complete)
    }
}

@Test func projectAndQualificationIsolation() async throws {
    #expect(try SampleProvider(project).binding.namespace == "2baecd8ad1b74b62d96215d292688b73b5086b75c144de8e09e64db052c6f50a")
    #expect(IntakeEnvironment.intake.root == "/Incoming")
    let testRoot = "/_Qualification/Incoming"
    #expect(IntakeEnvironment.qualification.root == testRoot)
    let foreign = Entry(tag: "folder", path: testRoot + "/case")
    try await fixture { root, mock in
        let store = try Coordinator(root: root)
        let source = Discovery(provider: mock, store: store)
        for path in [testRoot, "/Project Support/WsprryPi/Incoming", "/Support/WsprryPi/Incoming",
                     "/Support Bundle Intake/WsprryPi/Incoming"] {
            await mock.add([Entry(tag: "folder", path: path + "/case")], "bad")
            #expect(await source.sync(project) == .review)
        }
        #expect(try await store.dropboxPage(project).generation == 0)
        #expect(await source.sync(.qrssmac) == .review)
        let trialMock = try Mock(.qualification)
        await trialMock.expectRoot(testRoot)
        await trialMock.add([foreign], "test-only")
        let trial = Discovery(provider: trialMock, store: store, environment: .qualification)
        #expect(await trial.sync(project) == .current(downloaded: 0, unmatched: 0))
        #expect(await source.sync(project) == .review)
        #expect(await mock.downloads == 0)
    }
}

@Test func aggregateRequiresTwoFreshBoundReports() throws {
    func snapshot(_ name: String, time: Int64 = 100000, charged: Int64 = 10, ceiling: Int64 = 1024) throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "project": name, "environment": "qualification", "generation": 1, "measured": time,
            "ceiling": ceiling, "limit": 512, "active": charged, "uncertain": 1, "committed": 2, "abandoned": 3, "quarantine": 4
        ])
    }
    let pi = try snapshot("wsprrypi")
    func report(_ qr: Data?) -> CapacityReport {
        var feeds: [Project: Data] = [.wsprrypi: pi]
        feeds[.qrssmac] = qr
        return CapacityReport(authenticated: feeds, nowMilliseconds: 100000, qualification: true)
    }
    #expect(try report(snapshot("qrssmac")).totalCharged == 40)
    #expect(report(nil).projects[.qrssmac] == .missing)
    #expect(report(nil).totalCharged == nil)
    #expect(try report(snapshot("qrssmac", time: 39999)).projects[.qrssmac] == .stale)
    #expect(try report(snapshot("qrssmac", time: 39999)).totalCharged == nil)
    #expect(try report(snapshot("qrssmac", ceiling: 450 * 1024 * 1024)).totalCharged == nil)
    #expect(report(pi).totalCharged == nil)
    #expect(try report(snapshot("qrssmac", charged: 503)).totalCharged == nil)
    let valid: [Project: Data] = [.wsprrypi: pi, .qrssmac: try snapshot("qrssmac")]
    #expect(CapacityReport(authenticated: valid, nowMilliseconds: 100000, qualification: false).totalCharged == nil)
    #expect(CapacityReport(authenticated: valid, nowMilliseconds: 100000, qualification: true,
                           generation: 2).totalCharged == nil)
    #expect(try report(snapshot("qrssmac", charged: Int64.max)).totalCharged == nil)
}

@Test func reportRejectsBorrowingEvenWhenCombinedLimitsFit() throws {
    let mib: Int64 = 1024 * 1024
    func total(_ generation: Int64, _ pi: Int64, _ qr: Int64, qualification: Bool = true) throws -> Int64? {
        func feed(_ project: Project, base: Int64, limit: Int64) throws -> Data {
            try JSONSerialization.data(withJSONObject: [
                "project": project.rawValue, "environment": qualification ? "qualification" : "intake",
                "generation": generation, "measured": 100000, "ceiling": (qualification ? base : limit) * mib,
                "limit": limit * mib, "active": 1, "uncertain": 0, "committed": 0, "abandoned": 0, "quarantine": 0
            ])
        }
        let feeds: [Project: Data] = [
            .wsprrypi: try feed(.wsprrypi, base: 200, limit: pi),
            .qrssmac: try feed(.qrssmac, base: 250, limit: qr)
        ]
        return CapacityReport(authenticated: feeds, nowMilliseconds: 100000,
                              qualification: qualification, generation: generation).totalCharged
    }
    #expect(try total(1, 28, 52) == 2)
    #expect(try total(1, 29, 51) == nil)
    #expect(try total(2, 80, 128) == 2)
    #expect(try total(2, 79, 129) == nil)
    #expect(try total(1, 199, 251, qualification: false) == nil)
    #expect(try total(2, 199, 251, qualification: false) == 2)
    #expect(try total(2, 200, 251, qualification: false) == nil)
}

@Test(arguments: ["123", "anonymous"]) func directPairIsDownloadedOnceForReview(prefix: String) async throws {
    try await fixture { root, mock in
        let stem = "/Incoming/\(prefix)-12345678-abcd-4abc-b123-123456789abc"
        func direct(_ suffix: String) -> Entry {
            let path = stem + suffix
            let bytes = SampleProvider.bytes(path)
            return Entry(tag: "file", path: path, id: "id:" + suffix, revision: "ab",
                         hash: Fingerprint.calculate(bytes).dropbox, size: bytes.count)
        }
        let bundle = direct(".tar.gz.age"), sidecar = direct(".receipt.json")
        try await fixture { otherRoot, damaged in
            let reader = try Discovery(provider: damaged, store: Coordinator(root: otherRoot))
            await damaged.damage()
            await damaged.add([sidecar, bundle], "damaged")
            #expect(await reader.sync(project) == .review)
            #expect(try await reader.candidates().isEmpty)
        }
        func reconcile() async throws -> DirectCandidate {
            let source = try Discovery(provider: mock, store: Coordinator(root: root))
            await mock.add([sidecar], "r")
            #expect(await source.sync(project) == .current(downloaded: 0, unmatched: 1))
            await mock.add([bundle], "b")
            #expect(await source.sync(project) == .review)
            let original = try #require(try await source.candidates().first)
            await mock.add([sidecar, bundle], "again")
            #expect(await source.sync(project) == .review)
            #expect(await mock.downloads == 2)
            let candidates = try await source.candidates()
            let selected = try #require(candidates.first)
            #expect(selected.id == original.id)
            return selected
        }
        let selected = try await reconcile()
        let source = try Discovery(provider: mock, store: Coordinator(root: root))
        await mock.add([sidecar, bundle], "restart")
        #expect(await source.sync(project) == .review)
        #expect(try await source.candidates().first?.id == selected.id)
        let copy = try await source.snapshot(selected)
        #expect(copy.issue == (prefix == "123" ? "123" : nil))
        #expect(selected.invitationStem == (prefix == "123" ? nil : "12345678-abcd-4abc-b123-123456789abc"))
        await #expect(throws: SyncError.changed) { try await source.evidence(project: project, submission: selected.id) }
        #expect(copy.cipher == SampleProvider.bytes(bundle.path))
        #expect(copy.receipt == SampleProvider.bytes(sidecar.path))
        #expect(await mock.downloads == 2)
        await mock.add([Entry(tag: "file", path: "/Incoming/unexpected")], "invalid")
        #expect(await source.sync(project) == .review)
        await #expect(throws: SyncError.changed) { try await source.candidates() }
        await mock.add([Entry(tag: "deleted", path: sidecar.path)], "removed")
        _ = await source.sync(project)
        await #expect(throws: SyncError.changed) { try await source.snapshot(selected) }
        let binding = mock.binding
        let item = try bundle.object(.ciphertext, namespace: binding.namespace, maximum: project.encryptedLimit)
        #expect(binding.accepts(item))
        #expect(directStem(bundle.path, root: "/Incoming", project: .qrssmac) == nil)
        #expect(directStem(bundle.path, root: "/_Qualification/Incoming", project: project) == nil)
        #expect(directStem(stem + ".zip.age", root: "/Incoming", project: project) == nil)
    }
}

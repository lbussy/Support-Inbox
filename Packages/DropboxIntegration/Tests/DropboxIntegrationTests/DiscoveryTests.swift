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

private actor Mock: Provider {
    let namespace = "mock"
    var events: [Result<Page, SyncError>] = []
    var cursors: [String?] = []
    var downloads = 0
    var corrupt = false
    var interruption: SyncError?
    func interrupt(_ error: SyncError?) { interruption = error }

    func add(_ entries: [Entry], _ cursor: String, more: Bool = false) {
        events.append(.success(Page(entries: entries, cursor: cursor, has_more: more)))
    }
    func fail(_ error: SyncError) { events.append(.failure(error)) }
    func damage() { corrupt = true }
    func page(root: String, cursor: String?) throws -> Page {
        guard root == project.folder, !events.isEmpty else { throw SyncError.invalid }
        cursors.append(cursor)
        return try events.removeFirst().get()
    }
    func download(_ object: ProviderObject) throws -> Data {
        downloads += 1
        if object.role == .ciphertext, let interruption { throw interruption }
        if corrupt { return Data(repeating: 1, count: object.size) }
        return SampleProvider.bytes(object.path)
    }
}

private func fixture(_ work: (URL, Mock) async throws -> Void) async throws {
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
        await mock.add([Entry(tag: "deleted", path: project.folder + "/" + SampleProvider.folder)], "last")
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

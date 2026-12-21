import Testing
import Foundation
import IntakeCore
import IntakePersistence
import InboxSamples

private struct Failure: SampleSource {
    func check() async throws { throw CancellationError() }
}

@MainActor
struct InboxTests {
    let inbox = Inbox(items: Samples.cases(), source: Samples())

    @Test func initialReview() {
        #expect(inbox.folder == .review)
        #expect(inbox.selected?.id == "Case 492")
        #expect(inbox.visible.map(\.outcome) == [.ready, .partial, .legacy])
        #expect(inbox.contents(.quarantine).map(\.outcome) == [.mismatch])
        #expect(inbox.contents(.qr).count == 3)
        #expect(inbox.contents(.pi).count == 3)
        #expect(inbox.contents(.all).allSatisfy { $0.outcome.results.count == 5 })
    }

    @Test func archiveAndRestoreSample() {
        inbox.moveSample("Case 492")
        #expect(inbox.contents(.review).count == 2)
        #expect(inbox.selected?.id == "Case 491")
        inbox.query = "legacy"
        inbox.showingArchive = true
        #expect(inbox.query.isEmpty && inbox.folder == .all)
        #expect(inbox.visible.map(\.id) == ["Case 492"])
        #expect(inbox.contents(.pi).count == 2)
        inbox.moveSample("Case 492")
        #expect(inbox.visible.isEmpty && inbox.selected == nil)
        inbox.showingArchive = false
        #expect(inbox.contents(.review).count == 3)
    }

    @Test func resolutionKeepsSampleEvidenceAndPlacement() throws {
        let original = try #require(inbox.visible.first { $0.outcome == .legacy })
        inbox.selection = original.id
        inbox.setResolved(true, for: original.id)
        #expect(inbox.visible.count == 2 && inbox.selected?.id != original.id)
        inbox.folder = .resolved
        #expect(inbox.visible.count == 2)
        inbox.moveSample(original.id)
        inbox.showingArchive = true
        #expect(inbox.selected?.folder == .resolved)
        #expect(inbox.selected?.explanation == original.outcome.explanation)
        inbox.setResolved(false, for: original.id)
        #expect(inbox.selected?.status == original.status && inbox.selected?.outcome == .legacy)
        #expect(inbox.contents(.review, archived: true).count == 1)
        inbox.showingArchive = false
        for folder in [Folder.pending, .quarantine] {
            inbox.folder = folder
            let id = try #require(inbox.selection)
            inbox.setResolved(true, for: id)
            inbox.setResolved(false, for: id)
            #expect(inbox.selected?.folder == folder)
        }
    }

    @Test func searchAndSelection() {
        inbox.query = "  PARTIAL "
        #expect(inbox.selected?.id == "Case 491")
        inbox.folder = .pi
        #expect(inbox.visible.isEmpty && inbox.selected == nil)
        inbox.query = ""
        #expect(inbox.selected?.id == "Case 492")
        inbox.folder = .pending
        #expect(inbox.selected?.outcome.results.last == "Pending")
        inbox.folder = .quarantine
        #expect(inbox.selected?.outcome.results.last == "Blocked")
    }

    @Test func pauseAndCancellation() async {
        inbox.check()
        inbox.check()
        #expect(inbox.busy)
        inbox.query = "Legacy"
        #expect(inbox.selected?.outcome == .legacy)
        inbox.toggleMonitoring()
        await Task.yield()
        #expect(inbox.paused && !inbox.busy && inbox.lastCheck == nil)
        inbox.toggleMonitoring()
        #expect(!inbox.paused)
        inbox.stop()
    }

    @Test func resumeDuringManualCheck() {
        inbox.toggleMonitoring()
        #expect(inbox.activity.first == "Monitoring paused")
        inbox.check()
        #expect(inbox.paused && inbox.busy)
        inbox.toggleMonitoring()
        #expect(!inbox.paused && inbox.busy)
        #expect(inbox.activity.first == "Monitoring resumed")
        inbox.stop()
    }

    @Test func backgroundCheck() async throws {
        struct Quick: SampleSource { func check() async throws {} }
        let model = Inbox(items: [], source: Quick())
        model.monitor(every: .milliseconds(10))
        defer { model.stop() }
        for _ in 0..<100 where model.lastCheck == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(model.lastCheck != nil && model.selected == nil)
    }

    @Test func failureAndHistory() async throws {
        let model = Inbox(items: [], source: Failure())
        for _ in 0..<52 {
            model.check()
            for _ in 0..<100 where model.busy { try await Task.sleep(for: .milliseconds(1)) }
            #expect(model.failed && !model.busy && model.lastCheck == nil)
        }
        #expect(model.activity.count == 50)
    }
}


@Test func independentSampleProjects() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }

    func conflictingMarker() async throws {
        let store = try Coordinator(root: root)
        let first = try #require(UUID(uuidString: "00000000-0000-4000-8000-000000000001"))
        _ = try await store.admit(Declaration(project: .wsprrypi, identity: first, revision: 1,
                                              artifact: UUID(), bytes: 4))
    }
    try await conflictingMarker()
    let source = LocalSamples(root: root)
    do {
        try await source.check()
        Issue.record("The conflicting WsprryPi marker must signal an error")
    } catch StoreError.unavailable {}
    let events = try await source.prepare()
    #expect(events.filter { $0 == "Local sample · downloaded" }.count == 1)
    let paths = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Incoming").path)
    let file = try #require(paths.first)
    #expect(try Data(contentsOf: root.appendingPathComponent("Incoming/" + file)) == Data([0x53, 0x49, 0, 2]))
}

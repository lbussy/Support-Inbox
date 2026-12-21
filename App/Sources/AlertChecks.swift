#if DEBUG
import Foundation
import DropboxIntegration
import UserNotifications

@MainActor final class TestAlerts: AlertClient {
    var state = AlertAccess.undecided
    var prompts = 0
    var requests = [UNNotificationRequest]()
    var hold = false
    var waiting = false
    var fail = false
    var prompting = false
    var holdPrompt = false

    func access() async -> AlertAccess {
        waiting = true
        while hold { await Task.yield() }
        waiting = false
        return state
    }

    func authorize() async throws {
        prompts += 1
        prompting = true
        while holdPrompt { await Task.yield() }
        prompting = false
        state = .allowed
    }

    func submit(_ request: UNNotificationRequest) async throws {
        requests.append(request)
        if fail { throw CancellationError() }
    }
}

extension Application {
    static func checkAlerts(_ output: URL) async {
        precondition(MacAlerts.foreground == [.banner])
        let name = UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let config = "WsprryPiBetaReader"
        defaults.set(["account": "fake"], forKey: config)
        defaults.set("offline-shell", forKey: "WsprryPiMonitoring")
        let root = output.appendingPathComponent("AlertTests")
        let fake = TestAlerts()
        let alerts = PacketAlerts(client: fake, defaults: defaults, root: root)
        let status = DropboxStatus(demo: false, root: output, defaults: defaults)
        status.alerts = alerts
        let issue = DirectCandidate.synthetic(stem: "42-issue")
        let pin = DirectCandidate.synthetic(stem: "anonymous-follow")
        let replacement = DirectCandidate.synthetic(stem: issue.stem)
        let current = SyncStatus.current(downloaded: 0, unmatched: 1)
        var result = current
        var rows = [DirectCandidate]()
        status.simulatedCheck = { (result, rows) }
        func scan(_ items: [DirectCandidate], _ response: SyncStatus = .review) async {
            rows = items
            result = response
            status.checkBeta()
            while status.working { await Task.yield() }
        }
        status.prepareBeta()
        while status.working { await Task.yield() }
        await alerts.settle()
        precondition(!alerts.enabled && fake.prompts == 0)
        fake.hold = true
        alerts.change(true)
        while !fake.waiting { await Task.yield() }
        await scan([issue])
        alerts.change(false)
        fake.hold = false
        while fake.waiting { await Task.yield() }
        precondition(fake.prompts == 0)
        fake.holdPrompt = true
        alerts.change(true)
        while !fake.prompting { await Task.yield() }
        alerts.change(false)
        fake.holdPrompt = false
        while fake.prompting { await Task.yield() }
        precondition(!alerts.enabled && alerts.access == .unknown)
        alerts.change(true)
        await alerts.settle()
        precondition(fake.prompts == 1)
        await scan([issue])
        await scan([pin], .more)
        await scan([pin], .offline)
        await scan([])
        await scan([pin, pin, issue], current)
        await scan([issue, pin])
        await scan([])
        await scan([pin, issue])
        await alerts.settle()
        precondition(fake.requests.count == 1)
        precondition(fake.requests[0].content.body == "A new packet is ready for review.")
        await scan([replacement, .synthetic(stem: "anonymous-other")])
        await alerts.settle()
        precondition(fake.requests.count == 2)
        precondition(fake.requests[1].content.body == "New packets are ready for review.")
        precondition(Set(fake.requests.map(\.identifier)).count == 2)
        for request in fake.requests {
            let c = request.content
            precondition(c.title == "Support Inbox" && c.userInfo.isEmpty && c.sound == nil && c.badge == nil)
            precondition(UUID(uuidString: request.identifier) != nil && request.trigger == nil)
        }
        fake.state = .blocked
        let denied = DirectCandidate.synthetic(stem: "anonymous-denied")
        await scan([denied])
        await alerts.settle()
        alerts.change(false)
        alerts.change(true)
        await alerts.settle()
        precondition(alerts.access == .blocked && fake.prompts == 1)
        fake.state = .allowed
        alerts.refresh()
        while alerts.access != .allowed { await Task.yield() }
        await scan([denied])
        fake.fail = true
        let failed = DirectCandidate.synthetic(stem: "42-fail")
        await scan([failed])
        await scan([failed])
        await alerts.settle()
        precondition(fake.requests.count == 3 && status.candidates.first?.id == failed.id && !status.failed)
        fake.hold = true
        await scan([.synthetic(stem: "42-session")])
        while !fake.waiting { await Task.yield() }
        status.pause()
        while status.working { await Task.yield() }
        fake.hold = false
        await alerts.settle()
        precondition(fake.requests.count == 3)
        fake.hold = true
        rows = [.synthetic(stem: "42-late")]
        status.resume()
        while status.working { await Task.yield() }
        while !fake.waiting { await Task.yield() }
        defaults.removeObject(forKey: config)
        fake.hold = false
        await alerts.settle()
        precondition(fake.requests.count == 3 && status.candidates.isEmpty)

        let history = AlertHistory(root: root)
        func expect(_ ids: Set<UUID>, _ count: Int, _ ns: String = "second") async {
            let actual = await history.record(ids, namespace: ns)
            precondition(actual == count)
        }
        await expect([issue.id, UUID()], 1, "offline-shell")
        await expect([issue.id], 0)
        await expect([replacement.id], 1)
        let file = root.appendingPathComponent("PacketAlerts-second.json")
        try! Data("bad".utf8).write(to: file)
        await expect([issue.id], 0)
        try! FileManager.default.removeItem(at: file)
        try! FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        await expect([pin.id], 0)
        try! FileManager.default.removeItem(at: file)
        try! Data("[]".utf8).write(to: file)
        await expect([pin.id, replacement.id], 1)
        try! FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: root.path)
        let suppressed = UUID()
        await expect([suppressed], 0)
        try! FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: root.path)
        await expect([suppressed], 0)
        await expect([UUID()], 1)

        let resumed = PacketAlerts(client: fake, defaults: defaults, root: root)
        resumed.refresh()
        while resumed.access != .allowed { await Task.yield() }
        let login = Application(login: Login(service: TestLogin()), defaults: defaults,
                                inspectionRoot: output.appendingPathComponent("LoginTest"))
        login.dropbox.alerts = resumed
        defaults.set(["account": "fake"], forKey: config)
        defaults.set("offline-shell", forKey: "WsprryPiMonitoring")
        login.dropbox.simulatedCheck = { (.review, [issue, .synthetic(stem: "anonymous-new")]) }
        login.finishLaunch(atLogin: true)
        login.dropbox.prepareBeta()
        while login.dropbox.working { await Task.yield() }
        await resumed.settle()
        precondition(login.mainWindow == nil && fake.requests.count == 4 && fake.prompts == 1)
        precondition(fake.requests.last?.content.body == "A new packet is ready for review.")
        login.dropbox.pause()
    }
}
#endif

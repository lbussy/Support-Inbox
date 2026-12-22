#if DEBUG
import SwiftUI
import CryptoKit
import ServiceManagement
import InboxSamples
import IntakeCore
import IntakeSecurity
import DropboxIntegration

@MainActor final class TestLogin: LoginService {
    var status = SMAppService.Status.notRegistered
    var fail = false
    func enable() throws {
        if fail { throw CancellationError() }
        status = .requiresApproval
    }
    func disable() async throws { status = .notRegistered }
}

private struct OfflineInvitations: InvitationOperator {
    let namespace = "offline-shell"
    func issueInvitation(_ id: UUID) async throws -> String { throw CancellationError() }
    func invitationState(_ id: UUID, revoke: Bool) async throws -> String { throw CancellationError() }
}

extension Application {
    /// A separate nonvisual probe. It does not satisfy the shell or accessibility checks.
    static func runProjectChecks() {
        Task { @MainActor in
            let suite = "SupportInbox.external." + UUID().uuidString
            let defaults = UserDefaults(suiteName:suite)!
            let output = URL(fileURLWithPath:"/private/tmp").appendingPathComponent("inbox-review-" + UUID().uuidString)
            let code: Int32
            do {
                try FileManager.default.createDirectory(at:output,withIntermediateDirectories:false,
                                                        attributes:[.posixPermissions:0o700])
                let store = output.appendingPathComponent("Store")
                let seed = ProcessInfo.processInfo.environment["INBOX_TEST_UPGRADE"]
                if let seed {
                    guard seed.hasPrefix("/private/tmp/inbox-upgrade."), !seed.contains(".."),
                          seed.hasSuffix("/Database/support-inbox.sqlite") else { exit(2) }
                    let folder = store.appendingPathComponent("Database")
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                            attributes: [.posixPermissions: 0o700])
                    try FileManager.default.copyItem(at: URL(fileURLWithPath: seed),
                        to: folder.appendingPathComponent("support-inbox.sqlite"))
                }
                let app = Application(login:Login(service:TestLogin()),defaults:defaults, inspectionRoot:store)
                try await checkExternalProjects(app,defaults:defaults,output:output)
                if let seed {
                    let version = URL(fileURLWithPath: seed).deletingLastPathComponent()
                        .deletingLastPathComponent().lastPathComponent
                    let snapshot = store.appendingPathComponent("Database/before-v4-v\(version).sqlite")
                    precondition(FileManager.default.fileExists(atPath: snapshot.path))
                    print("Upgraded project workflow passed from schema", version)
                }
                code = 0
            } catch {
                print("External project check failed.")
                code = 1
            }
            defaults.removePersistentDomain(forName:suite)
            try? FileManager.default.removeItem(at:output)
            exit(code)
        }
        RunLoop.main.run()
    }

    static func runChecks(_ app: NSApplication) {
        DispatchQueue.global().asyncAfter(deadline: .now() + 80) {
            FileHandle.standardError.write(Data("Shell check timed out\n".utf8))
            exit(1)
        }
        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent("SupportInbox-" + UUID().uuidString, isDirectory: true)
        try! FileManager.default.createDirectory(at: output, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        precondition(FileManager.default.changeCurrentDirectoryPath(output.path))
        print("Captures: " + output.path)
        let service = TestLogin()
        let login = Login(service: service)
        let source = LocalSamples(root: output.appendingPathComponent("Ledger"))
        let inbox = Inbox(items: Samples.cases(), source: source)
        let delegate = Application(inbox: inbox, login: login, inspectionRoot: output.appendingPathComponent("Private"))
        precondition(delegate.dropbox.alerts == nil)
        app.delegate = delegate
        Task { @MainActor in
            try! await Task.sleep(for: .milliseconds(400))
            guard let window = delegate.mainWindow, let menu = delegate.item?.menu else {
                fatalError("Missing window or status item")
            }
            @MainActor func invoke(_ action: Selector) {
                delegate.menuNeedsUpdate(menu)
                let index = menu.indexOfItem(withTarget: delegate, andAction: action)
                precondition(index >= 0 && menu.items[index].isEnabled)
                menu.performActionForItem(at: index)
            }
            precondition(window.isVisible && inbox.folder == .review)
            let duplicate = Application(inbox: inbox, login: login)
            precondition(!duplicate.acquireLock())
            inbox.query = ""
            try! await capture(window, "light", .aqua, size: NSSize(width: 1050, height: 660))
            guard let table = submissionTable(window.contentView!) else { fatalError("Missing submission table") }
            precondition(table.numberOfRows == 3 && table.selectedRow == 0)
            precondition(window.makeFirstResponder(table))
            let arrow = String(UnicodeScalar(NSDownArrowFunctionKey)!)
            let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad],
                                       timestamp: ProcessInfo.processInfo.systemUptime,
                                       windowNumber: window.windowNumber, context: nil,
                                       characters: arrow, charactersIgnoringModifiers: arrow,
                                       isARepeat: false, keyCode: 125)!
            window.sendEvent(key)
            try! await Task.sleep(for: .milliseconds(100))
            precondition(inbox.selected?.outcome == .partial)
            inbox.folder = .quarantine
            try! await capture(window, "dark", .darkAqua, size: NSSize(width: 820, height: 570))
            inbox.query = "no results"
            try! await capture(window, "empty", .aqua, size: NSSize(width: 820, height: 570))
            inbox.query = ""
            inbox.folder = .review
            inbox.setResolved(true, for: "Case 492")
            inbox.folder = .resolved
            try! await capture(window, "resolved", .aqua, size: NSSize(width: 820, height: 570))
            precondition(submissionTable(window.contentView!)?.numberOfRows == 2)
            inbox.setResolved(false, for: "Case 492")
            inbox.folder = .review
            precondition(inbox.contents(.review).count == 3)
            inbox.moveSample("Case 492")
            inbox.showingArchive = true
            try! await capture(window, "demo-archive", .aqua, size: NSSize(width: 820, height: 570))
            precondition(inbox.selected?.id == "Case 492" && submissionTable(window.contentView!)?.numberOfRows == 1)
            inbox.moveSample("Case 492")
            inbox.showingArchive = false
            inbox.folder = .review
            invoke(#selector(check))
            precondition(inbox.busy)
            window.close()
            try! await Task.sleep(for: .milliseconds(80))
            precondition(!window.isVisible && inbox.busy && !inbox.paused)
            for _ in 0..<60 where inbox.busy { try! await Task.sleep(for: .milliseconds(100)) }
            precondition(inbox.lastCheck != nil && !inbox.busy)
            precondition(inbox.storage == StorageSummary(stored: 8, reserved: 0, outstanding: 0, unmatched: 0))
            let events = try! await source.prepare()
            precondition(events.filter { $0 == "Local sample · downloaded" }.count == 2)
            delegate.finishLaunch(atLogin: true)
            precondition(!window.isVisible && app.activationPolicy() == .accessory)
            invoke(#selector(showInbox))
            precondition(app.activationPolicy() == .regular)
            precondition(window.isVisible && delegate.mainWindow === window)
            invoke(#selector(check))
            invoke(#selector(toggle))
            precondition(inbox.paused && !inbox.busy)
            invoke(#selector(toggle))
            precondition(!inbox.paused)
            invoke(#selector(showActivity))
            precondition(delegate.activity?.isVisible == true)
            window.close()
            precondition(app.activationPolicy() == .regular)
            delegate.activity?.close()
            precondition(app.activationPolicy() == .accessory)
            invoke(#selector(showInbox))
            invoke(#selector(settings))
            guard let prefs = delegate.preferences, prefs.isVisible else { fatalError("Settings") }
            try! await capture(prefs, "settings", .aqua, size: NSSize(width: 600, height: 390))
            delegate.dropbox.refresh()
            while delegate.dropbox.checking { await Task.yield() }
            precondition(delegate.dropbox.pi == .current(downloaded: 1, unmatched: 0))
            precondition(delegate.dropbox.qr == .current(downloaded: 0, unmatched: 1))
            let accounts = NSWindow(contentViewController: NSHostingController(rootView: DropboxAccounts(status: delegate.dropbox)))
            accounts.isReleasedWhenClosed = false
            accounts.title = "Accounts"
            accounts.makeKeyAndOrderFront(nil)
            try! await capture(accounts, "accounts", .aqua, size: NSSize(width: 510, height: 260))
            try! await capture(accounts, "accounts-dark", .darkAqua, size: NSSize(width: 550, height: 300))
            accounts.close()
            let invitations = NSWindow(contentViewController: NSHostingController(rootView:
                Form { InvitationSection(reader: OfflineInvitations()) }.formStyle(.grouped)))
            invitations.isReleasedWhenClosed = false
            invitations.title = "Accounts"
            invitations.makeKeyAndOrderFront(nil)
            try! await capture(invitations, "invitations", .aqua, size: NSSize(width: 510, height: 560))
            try! await capture(invitations, "invitations-dark", .darkAqua, size: NSSize(width: 550, height: 540))
            invitations.close()
            let display = NSWindow(contentViewController: NSHostingController(rootView: StorageView(inbox: inbox)))
            display.isReleasedWhenClosed = false
            display.title = "Storage"
            display.makeKeyAndOrderFront(nil)
            try! await capture(display, "storage", .darkAqua, size: NSSize(width: 550, height: 300))
            display.close()
            login.change(true)
            while login.changing { await Task.yield() }
            precondition(login.status == .requiresApproval)
            login.change(false)
            while login.changing { await Task.yield() }
            precondition(login.status == .notRegistered)
            service.fail = true
            login.change(true)
            while login.changing { await Task.yield() }
            precondition(login.error != nil && login.status == .notRegistered)
            prefs.close()
            delegate.showInspection()
            delegate.importFile()
            precondition(delegate.inspection == nil && delegate.dropbox.reader == nil)
            let suite = "SupportInbox.shell." + UUID().uuidString
            let defaults = UserDefaults(suiteName: suite)!
            defer { defaults.removePersistentDomain(forName: suite) }
            let live = Application(login: login, defaults: defaults, inspectionRoot: output.appendingPathComponent("Offline"))
            let temporary = URL(fileURLWithPath: "/private/tmp").appendingPathComponent("inbox-ui-" + UUID().uuidString)
            let external = Application(login: login, defaults: defaults, inspectionRoot: temporary)
            try! await checkExternalProjects(external,defaults:defaults,output:output)
            try! FileManager.default.moveItem(at: temporary, to: output.appendingPathComponent("External"))
            try! await checkLocalFolder(output)
            await checkAlerts(output)
            await checkLive(live, defaults)
            live.showInspection()
            guard let inspection = live.inspection else { fatalError("Missing inspection window") }
            try! await capture(inspection, "inspection-empty", .aqua, size: NSSize(width: 760, height: 480))
            let sample = try! makeZIP(output)
            live.inspector.load([sample])
            while live.inspector.busy { try! await Task.sleep(for: .milliseconds(20)) }
            precondition(live.inspector.report?.entries.count == 2)
            precondition(live.inspector.report?.origin == .legacy)
            precondition(live.inspector.report?.checks == .structure)
            precondition(live.inspector.selected == nil)
            try! await capture(inspection, "inventory", .aqua, size: NSSize(width: 910, height: 560))
            // Exercise the link layout independently of the synthetic ZIP's origin.
            precondition(live.inspector.links.isEmpty)
            var contact = Concern()
            contact.issue = "42"
            contact.email = "alex@example.invalid"
            live.inspector.links = SubmissionLink.destinations(issue: nil, invitation: contact)
            live.inspector.selected = "support-summary.txt"
            try! await capture(inspection, "preview", .darkAqua, size: NSSize(width: 760, height: 480))
            let invalid = output.appendingPathComponent("broken.zip")
            try! Data("synthetic".utf8).write(to: invalid)
            live.inspector.load([invalid])
            while live.inspector.busy { try! await Task.sleep(for: .milliseconds(20)) }
            precondition(live.inspector.links.isEmpty)
            precondition(live.inspector.blocked && live.inspector.report == nil)
            try! await capture(inspection, "blocked", .aqua, size: NSSize(width: 760, height: 480))
            inspection.close()
            precondition(live.inspector.message == nil)
            print("Shell checks passed")
            invoke(#selector(quit))
        }
        withExtendedLifetime(delegate) { app.run() }
    }

    private static func checkExternalProjects(_ live: Application, defaults: UserDefaults, output: URL)
        async throws
    {
        let env = ProcessInfo.processInfo.environment
        guard let fixtures = env["INBOX_SYNTHETIC_PAIRS"], let binary = env["INBOX_TEST_AGE"],
            let pin = env["INBOX_TEST_PIN"]
        else { throw VerificationError.executable }
        let fm = FileManager.default
        let base = URL(fileURLWithPath: fixtures)
        let parent = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(
            "Support Inbox Fixtures-" + UUID().uuidString)
        try fm.createDirectory(
            at: parent, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let root = try SyncFolder(parent, namespace: "standard")
        defaults.set(try JSONEncoder().encode(root), forKey: "DiscoveryParent")
        let reviewer = live.inspector.reviewer
        let status = live.dropbox
        status.standardReviewer = reviewer
        status.exerciseMissedEvents = true
        let wallClock = CommandLine.arguments.contains("--check-external-projects")
            && env["INBOX_TEST_REAL_TIMER"] == "1"
        let started = ContinuousClock.now
        status.startDiscovery()
        if !wallClock { status.scheduleDiscovery(interval: .milliseconds(100)) }
        precondition(status.candidatesForSetup.isEmpty)
        for name in ["weather", "radio"] {
            try fm.createDirectory(at: parent.appendingPathComponent(name), withIntermediateDirectories: false)
        }
        let unexpected = parent.appendingPathComponent("Unapproved")
        try fm.createDirectory(at: unexpected, withIntermediateDirectories: false)
        let deadline = started + .seconds(wallClock ? 325 : 5)
        while status.candidatesForSetup.count != 3 && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(25))
        }
        precondition(status.candidatesForSetup.count == 3 && status.watching.isEmpty)
        if wallClock {
            let elapsed = started.duration(to: .now)
            precondition(elapsed >= .seconds(300))
            print("Production discovery elapsed", elapsed)
        }
        status.scheduleDiscovery()
        precondition(status.canCheckInbox && !status.canCheck)
        // Exercise the real wake callback without sleeping the host or notifying other apps.
        let wake = NSSelectorFromString("wake")
        precondition(live.responds(to: wake))
        try fm.removeItem(at: unexpected)
        _ = live.perform(wake)
        precondition(status.candidatesForSetup.count == 2 && status.watching.isEmpty)
        try fm.createDirectory(at: unexpected, withIntermediateDirectories: false)
        _ = live.perform(wake)
        precondition(status.candidatesForSetup.count == 3 && status.watching.isEmpty)
        print("Wake callback reconciled missed events without authorizing monitoring")
        try fm.removeItem(at: unexpected)
        status.checkInbox()
        precondition(status.candidatesForSetup.count == 2)
        status.exerciseMissedEvents = false
        let children = status.candidatesForSetup.filter { $0.location.lastPathComponent != "Unapproved" }
        precondition(children.count == 2)
        print("Scheduled discovery with file events suppressed passed")
        let age = try Age(executable: URL(fileURLWithPath: binary), sha256: pin)
        let notifications = TestAlerts()
        notifications.state = .allowed
        let alerts = PacketAlerts(client: notifications, defaults: defaults,
                                  root: output.appendingPathComponent("ExternalAlerts"))
        status.alerts = alerts
        alerts.change(true)
        await alerts.settle()
        for child in children {
            let name = child.location.lastPathComponent
            try await reviewer.createManualProject(id: name, label: name)
            try status.bind(child, to: name)
            let projects = try await reviewer.installedProjects()
            guard let project = projects.first(where: { $0.id == name }) else { fatalError("Missing project") }
            let branding = child.location.appendingPathComponent("Branding")
            try fm.createDirectory(at: branding, withIntermediateDirectories: false)
            try Data(
                base64Encoded:
                    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg=="
            )!.write(to: branding.appendingPathComponent("icon.png"))
            let review = try await reviewer.stage(
                project, folder: child.location, configuration: false, branding: true)
            try await reviewer.applyStage(review, sample: nil, authorized: { child.accessible })
            let pixels = try await reviewer.artwork(name)?.icon?.pixels
            precondition(pixels == Data([255, 0, 0, 255]))
            let source = base.appendingPathComponent(name)
            let stem = "27dc4ace-ef1b-40b5-9ecc-78bf21060847"
            let reference = try JSONDecoder().decode(ProjectKey.self,from:JSONSerialization.data(withJSONObject:[
                "project":name, "label":"test-key", "recipient":"synthetic-" + name,
                "reference":UUID().uuidString, "fingerprint":"disposable"
            ]))
            let pause = name == "weather"
            notifications.hold = pause
            let before = notifications.requests.count
            let suffixes = name == "radio" ? [".zip.age", ".receipt.json"] : [".receipt.json", ".zip.age"]
            for (index,suffix) in suffixes.enumerated() {
                try fm.copyItem(
                    at: source.appendingPathComponent(stem + suffix),
                    to: child.location.appendingPathComponent(stem + suffix))
                try await status.exerciseMonitor(name,key:reference)
                let history = try await reviewer.history(name)
                precondition(history.count == index)
            }
            if pause {
                let until = ContinuousClock.now + .seconds(3)
                while !notifications.waiting && ContinuousClock.now < until { await Task.yield() }
                precondition(notifications.waiting)
                status.monitor(name, enabled: false)
                notifications.hold = false
            }
            await alerts.settle()
            precondition(notifications.requests.count == before + (pause ? 0 : 1))
            try await status.exerciseMonitor(name, key: reference)
            await alerts.settle()
            precondition(notifications.requests.count == before + (pause ? 0 : 1))
            status.monitor(name, enabled: false)
            precondition(!status.watching.contains(name))
            let listed = try child.standardReceipts()
            precondition(listed.count == 1)
            let receipt = listed[0]
            _ = try await reviewer.admitPair(
                receipt: receipt, project: project, key: "test-key", recipient:reference.recipient, authorized: { child.accessible })
            let key = try Data(contentsOf: base.appendingPathComponent(name + ".identity"))
            let cases = try await reviewer.history(name)
            precondition(cases.count == 1 && cases[0].outcome == "pending")
            status.lockStandardReview()
            do {
                _ = try await reviewer.decrypt(
                    cases[0], receipt: receipt, age: age, lookup: { key },
                    authorized: { await status.unlocked }, approve: { true })
                fatalError("Locked inspection succeeded")
            } catch VerificationError.denied {}
            status.unlockStandardReview()
            let count = try await reviewer.decrypt(
                cases[0], receipt: receipt, age: age, lookup: { key },
                authorized: { await status.unlocked }, approve: { true })
            precondition(count == 1)
            let moved = output.appendingPathComponent("Unavailable-" + name)
            try fm.moveItem(at: child.location, to: moved)
            precondition(!child.accessible)
            status.scanParent()
            let result = try await reviewer.importZIP(base.appendingPathComponent(name + ".zip"), for: project)
            precondition(result == 1)
            try fm.moveItem(at: moved, to: child.location)
            precondition(child.accessible)
        }
        print("First alert, duplicate suppression and pause during delayed authorization passed")
        status.projectSnapshot = try await reviewer.installedProjects()
        for project in status.projectSnapshot { await status.refreshCases(project.id) }
        if CommandLine.arguments.contains("--shell-check") {
            try await checkDefinitionSheets(status, reviewer: reviewer)
            let library = NSWindow(contentViewController: NSHostingController(rootView:
                InboxView(status: status, inbox: nil, importFile: {}, settings: {})))
            library.isReleasedWhenClosed = false
            library.makeKeyAndOrderFront(nil)
            defer { library.close() }
            try await capture(library, "external", .aqua, size: NSSize(width: 1050, height: 660))
            guard let table = submissionTable(library.contentView!), table.numberOfRows == 4
            else { fatalError("Expected four external cases") }
            precondition(library.makeFirstResponder(table))
            for (code, scalar) in [(125, NSDownArrowFunctionKey), (125, NSDownArrowFunctionKey), (126, NSUpArrowFunctionKey)] {
                let before = table.selectedRow
                let arrow = String(UnicodeScalar(scalar)!)
                library.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero,
                    modifierFlags: [.function, .numericPad], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: library.windowNumber, context: nil, characters: arrow,
                    charactersIgnoringModifiers: arrow, isARepeat: false, keyCode: UInt16(code))!)
                try await Task.sleep(for: .milliseconds(150))
                precondition(table.selectedRow == max(0, before + (code == 125 ? 1 : -1)))
            }
            status.inboxControls.projectID = "weather"
            status.inboxControls.query = "27dc4ace"
            try await capture(library, "external-filter", .darkAqua, size: NSSize(width: 820, height: 570))
            precondition(table.numberOfRows == 1)
            table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            try await capture(library, "external-detail", .darkAqua, size: NSSize(width: 820, height: 570))
            precondition(hasLabel(library, label: "Open Case…"))
            let shortcut = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: library.windowNumber,
                context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
            precondition(library.performKeyEquivalent(with: shortcut))
            try await Task.sleep(for: .milliseconds(500))
            guard let detail = library.attachedSheet else { fatalError("Missing case history") }
            try await capture(detail, "external-history", .darkAqua, size: detail.contentView!.bounds.size)
            precondition(hasLabel(detail, label: "Done") && hasLabel(detail, label: "Decrypt…"))
            precondition(!hasLabel(detail, label: "Reinspect"))
            try await dismissWithEscape(detail)
            precondition(library.attachedSheet == nil)
            print("External queue, arrow navigation, filtered case shortcut and Escape passed")
        }
        let backup = output.appendingPathComponent("Recovered")
        try await reviewer.backup(to: backup)
        let restored = ManualInspection(root: backup)
        let originalToken = try await reviewer.installationID()
        let recoveredToken = try await restored.installationID()
        precondition(originalToken != recoveredToken)
        defaults.set(originalToken, forKey: "StandardInstallation")
        defaults.set(["weather"], forKey: "StandardWatching")
        let recoveredStatus = DropboxStatus(demo: false, root: output, defaults: defaults)
        recoveredStatus.standardReviewer = restored
        recoveredStatus.startDiscovery()
        let limit = ContinuousClock.now + .seconds(3)
        while defaults.object(forKey: "StandardWatching") != nil && ContinuousClock.now < limit {
            await Task.yield()
        }
        precondition(defaults.object(forKey: "StandardWatching") == nil && recoveredStatus.watching.isEmpty)
        precondition(recoveredStatus.bindings["weather"]?.accessible == true)
        print("Restored watchers paused with reachable original folders passed")
        try fm.moveItem(at: parent, to: output.appendingPathComponent("Detached"))
        status.scanParent()
        precondition(!root.accessible && status.watching.isEmpty)
        for name in ["weather", "radio"] {
            let items = try await restored.history(name)
            precondition(items.count == 2 && items.allSatisfy { $0.outcome == "inspected" })
            let pixels = try await restored.artwork(name)?.icon?.pixels
            precondition(pixels == Data([255, 0, 0, 255]))
            let count = try await restored.reopen(items[0])
            precondition(count == 1)
            let key = try Data(contentsOf: base.appendingPathComponent(name + ".identity"))
            let receipt = base.appendingPathComponent(name + "/" + items[1].uuid + ".receipt.json")
            let checked = try await restored.decrypt(
                items[1], receipt: receipt, age: age, lookup: { key }, authorized: { true }, approve: { true })
            precondition(checked == 1)
        }
        print("Two standard projects, lock, detached source, and private restore passed")
    }


    private static func dismissWithEscape(_ sheet: NSWindow) async throws {
        let escape = String(UnicodeScalar(27)!)
        sheet.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: sheet.windowNumber,
            context: nil, characters: escape, charactersIgnoringModifiers: escape,
            isARepeat: false, keyCode: 53)!)
        try await Task.sleep(for: .milliseconds(500))
    }

    private static func checkDefinitionSheets(_ status: DropboxStatus, reviewer: ManualInspection) async throws {
        guard let child = status.bindings["weather"],
              let project = status.projectSnapshot.first(where: { $0.id == "weather" })
        else { fatalError("Missing weather setup") }
        let folder = child.location.appendingPathComponent("Configuration")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let url = try await reviewer.projectsFolder().appendingPathComponent("weather.json")
        let body = String(decoding: project.bytes, as: UTF8.self)
        for (target, revision) in [(url, 2), (folder.appendingPathComponent("weather.json"), 3)] {
            let edit = body.replacingOccurrences(of: #""revision":1"#, with: "\"revision\":\(revision)")
            try Data(edit.utf8).write(to: target)
        }
        for staged in [false, true] {
            let panel = NSWindow(contentViewController: NSHostingController(rootView: Form {
                LocalProjects(reviewer: reviewer, status: status, exerciseConfiguration: staged)
            }.formStyle(.grouped)))
            panel.isReleasedWhenClosed = false
            defer { panel.close() }
            NSApp.activate()
            panel.makeKeyAndOrderFront(nil)
            try await capture(panel, staged ? "folder-proposals" : "local-proposals",
                              staged ? .darkAqua : .aqua, size: NSSize(width: 780, height: 640))
            if !staged { pressControl(panel, "Reload Definitions") }
            try await Task.sleep(for: .milliseconds(550))
            guard let sheet = panel.attachedSheet else { fatalError("Missing review sheet") }
            if staged {
                pressControl(sheet, "Use the folder copy instead")
            }
            try await capture(sheet, staged ? "source-choice" : "reload-review",
                              staged ? .darkAqua : .aqua, size: sheet.contentView!.bounds.size)
            precondition(hasLabel(sheet, label: "Cancel"))
            let hashes = staged
                ? [("Local SHA-256", url), ("Folder SHA-256", folder.appendingPathComponent("weather.json"))]
                : [("SHA-256", url)]
            for (label, file) in hashes {
                let digest = SHA256.hash(data: try Data(contentsOf: file)).map { String(format: "%02x", $0) }.joined()
                precondition(hasLabel(sheet, label: label + " " + digest), "Missing full accessible SHA-256")
            }
            try await dismissWithEscape(sheet)
            let active = try await reviewer.installedProjects()
            precondition(panel.attachedSheet == nil && active.first { $0.id == "weather" }?.generation == project.generation)
        }
        print("Rendered reload cancellation and staged source selection passed")
    }

    private static func pressControl(_ window: NSWindow, _ label: String) {
        func press(_ element: Any, _ depth: Int) -> Bool {
            guard depth < 24, let node = element as? NSObject else { return false }
            func attribute(_ name: String) -> Any? {
                node.responds(to: NSSelectorFromString(name)) ? node.value(forKey: name) : nil
            }
            if attribute("accessibilityLabel") as? String == label || attribute("accessibilityTitle") as? String == label {
                if (node as AnyObject).accessibilityPerformPress?() == true { return true }
            }
            let children = attribute("accessibilityChildren") as? [Any] ?? []
            return children.contains { press($0, depth + 1) }
        }
        precondition(press(window, 0), "Cannot activate " + label + " visible=\(hasLabel(window, label: label))")
    }

    private static func checkReaderOrders(_ folder: URL, output: URL) async throws {
        let fm = FileManager.default
        for legacyFirst in [true, false] {
            let suite = "SupportInbox.orders." + UUID().uuidString
            let defaults = UserDefaults(suiteName: suite)!
            defer { defaults.removePersistentDomain(forName: suite) }
            let parent = folder.appendingPathComponent(suite)
            defer { try? fm.removeItem(at: parent) }
            let legacy = parent.appendingPathComponent("Legacy")
            let other = parent.appendingPathComponent("Weather")
            for url in [legacy, other] { try fm.createDirectory(at: url, withIntermediateDirectories: true) }
            let root = output.appendingPathComponent(suite)
            try fm.createDirectory(at: root, withIntermediateDirectories: false)
            let status = DropboxStatus(demo: false, root: root, defaults: defaults)
            status.prepareBeta(storageRoot: root)
            guard let reader = status.reader else { fatalError("Missing synthetic reader") }
            let choice = try SyncFolder(legacy, namespace: reader.namespace)
            if !legacyFirst { try status.setParent(parent) }
            try status.setFolder(choice)
            while status.working { await Task.yield() }
            if legacyFirst { try status.setParent(parent) }
            guard let child = status.candidatesForSetup.first, status.candidatesForSetup.count == 1,
                  child.location.lastPathComponent == "Weather" else { fatalError("Legacy branch discovered") }
            try status.bind(child, to: "weather")
            do {
                try status.setFolder(SyncFolder(other, namespace: reader.namespace))
                fatalError("Replaced approved standard reader")
            } catch SyncError.folderIdentity {}
            do {
                try status.setParent(legacy)
                fatalError("Overlapped legacy reader")
            } catch {}
            let stem = "414-" + UUID().uuidString.lowercased()
            for suffix in [".tar.gz.age", ".receipt.json"] {
                try Data("fixture".utf8).write(to: legacy.appendingPathComponent(stem + suffix))
            }
            for _ in 0..<2 {
                status.checkInbox()
                while status.working { await Task.yield() }
                precondition(status.candidates.count == 1 && status.candidates.first?.stem == stem)
                precondition(status.candidatesForSetup.isEmpty && status.folder == choice)
            }
            let replacement = folder.appendingPathComponent(suite + "-new")
            defer { try? fm.removeItem(at: replacement) }
            try fm.createDirectory(at: replacement.appendingPathComponent("Weather"), withIntermediateDirectories: true)
            try status.setParent(replacement)
            precondition(status.bindings["weather"] == child && status.candidatesForSetup.count == 1)
            status.pause()
        }
        print("Both reader orders, duplicate rescan and same-name parent switch passed")
    }

    private static func checkLocalFolder(_ root: URL) async throws {
        let suite = "SupportInbox.folder." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let folder = URL(fileURLWithPath: "/private/tmp").appendingPathComponent("Local Inbox " + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        try await checkReaderOrders(folder, output: root)
        let savedID = try await exerciseFolder(folder, root: root, defaults: defaults)
        try await archiveReplacement(root: root, defaults: defaults, savedID: savedID)
        try await checkPlacement(root: root, defaults: defaults, id: savedID)
        let restored = DropboxStatus(demo: false, root: root, defaults: defaults)
        restored.prepareBeta(storageRoot: root)
        while restored.working { await Task.yield() }
        precondition(restored.candidates.first?.id == savedID && restored.archives.count == 1)
        restored.resume()
        while restored.working { await Task.yield() }
        precondition(restored.monitoring && restored.candidates.first?.id == savedID)
        restored.pause()
        let offline = folder.appendingPathExtension("offline")
        try FileManager.default.moveItem(at: folder, to: offline)
        defer { try? FileManager.default.moveItem(at: offline, to: folder) }
        restored.checkBeta()
        while restored.working { await Task.yield() }
        precondition(restored.candidates.isEmpty && restored.archives.count == 2)
        precondition(!restored.canRestore(savedID))
        try FileManager.default.moveItem(at: offline, to: folder)
        restored.checkBeta()
        while restored.working { await Task.yield() }
        precondition(restored.candidates.first?.id == savedID && restored.archives.count == 1)
    }

    private static func archiveReplacement(root: URL, defaults: UserDefaults, savedID: UUID) async throws {
        let reopened = DropboxStatus(demo: false, root: root, defaults: defaults)
        reopened.prepareBeta(storageRoot: root)
        while reopened.working { await Task.yield() }
        precondition(!reopened.monitoring && reopened.candidates.first?.id == savedID)
        precondition(reopened.archives.count == 1 && reopened.archives.first?.id != savedID)
        reopened.archive(savedID)
        while reopened.working { await Task.yield() }
        precondition(reopened.candidates.isEmpty && reopened.archives.count == 2)
    }

    private static func checkPlacement(root: URL, defaults: UserDefaults, id: UUID) async throws {
        let fresh = DropboxStatus(demo: false, root: root, defaults: defaults)
        fresh.prepareBeta(storageRoot: root)
        while fresh.working { await Task.yield() }
        precondition(!fresh.failed && fresh.candidates.isEmpty && fresh.archives.count == 2)
        precondition(fresh.canRestore(id))
        fresh.restore(id)
        while fresh.working { await Task.yield() }
        precondition(fresh.candidates.first?.id == id && fresh.archives.count == 1)
        fresh.archive(id)
        while fresh.working { await Task.yield() }
        precondition(fresh.candidates.isEmpty && fresh.archives.count == 2)
        precondition(fresh.canRestore(id))
        fresh.restore(id)
        while fresh.working { await Task.yield() }
        precondition(fresh.candidates.first?.id == id && fresh.archives.count == 1)
    }

    private static func exerciseFolder(_ folder: URL, root: URL, defaults: UserDefaults) async throws -> UUID {
        let status = DropboxStatus(demo: false, root: root, defaults: defaults)
        status.prepareBeta(storageRoot: root)
        let reader = status.reader!
        try status.setFolder(SyncFolder(folder, namespace: reader.namespace))
        while status.working { await Task.yield() }
        precondition(status.monitoring && status.candidates.isEmpty)
        let stem = "414-" + UUID().uuidString.lowercased()
        let cipher = folder.appendingPathComponent(stem + ".tar.gz.age")
        try Data("test".utf8).write(to: folder.appendingPathComponent(stem + ".receipt.json"))
        try Data("test".utf8).write(to: cipher)
        func waitForChange(_ ready: () -> Bool) async throws {
            for _ in 0..<100 {
                if ready() && !status.working { return }
                try await Task.sleep(for: .milliseconds(50))
            }
            preconditionFailure("Missing local event")
        }
        try await waitForChange { status.candidates.count == 1 }
        let id = status.candidates[0].id
        try Data("edit".utf8).write(to: cipher)
        try await waitForChange { status.candidates.first.map { $0.id != id } == true }
        let settings = NSWindow(contentViewController: NSHostingController(rootView: DropboxAccounts(status: status)))
        settings.isReleasedWhenClosed = false
        settings.makeKeyAndOrderFront(nil)
        try await capture(settings, "local-folder", .aqua, size: NSSize(width: 550, height: 350))
        try await capture(settings, "local-folder-dark", .darkAqua, size: NSSize(width: 550, height: 350))
        settings.close()
        settings.contentViewController = nil
        let selected = status.candidates[0]
        let history = try await reader.maintenance()
        let oldLink = try history.link(for: selected.id)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        _ = await status.perform(selected.id, history, reader: reader, reveal: false, valid: { true }, pasteboard: board)
        precondition(board.string(forType: .string) == cipher.absoluteString)
        status.showingArchive = true
        let emptyArchive = NSWindow(contentViewController: NSHostingController(rootView:
            InboxView(status: status, inbox: nil, importFile: {}, settings: {})))
        emptyArchive.isReleasedWhenClosed = false
        emptyArchive.makeKeyAndOrderFront(nil)
        try await capture(emptyArchive, "archive-empty", .aqua, size: NSSize(width: 830, height: 570))
        try await capture(emptyArchive, "archive-empty-dark", .darkAqua, size: NSSize(width: 830, height: 570))
        emptyArchive.close()
        emptyArchive.contentViewController = nil
        status.showingArchive = false
        status.setResolved(true, for: selected.id)
        precondition(!status.working && status.records[selected.id]?.decision == .active)
        status.archive(selected.id)
        while status.working { await Task.yield() }
        precondition(status.archives.first?.id == selected.id && status.candidates.isEmpty)
        precondition(status.records[selected.id]?.first ?? 0 > 0 && status.records[selected.id]?.check == .unchecked)
        status.checkBeta()
        while status.working { await Task.yield() }
        precondition(status.candidates.isEmpty && status.archives.count == 1)
        precondition(FileManager.default.fileExists(atPath: cipher.path))
        let archivedReport = try await reader.maintenance()
        let originals = try await reader.actions().localSelection(selected.id, report: archivedReport, folder: status.folder)
        precondition(originals.canTrash)
        let beforeRemoval = status.lastCheck
        try FileManager.default.removeItem(at: cipher)
        try await waitForChange { status.lastCheck != beforeRemoval && status.candidates.isEmpty }
        var opened: UUID?
        status.openReview = { _, item, retained in
            precondition(retained)
            opened = item.id
        }
        status.follow(oldLink.text)
        try await waitForChange { opened == selected.id }
        let saved = try await reader.archived(selected)
        precondition(saved.cipher == Data("edit".utf8))
        status.showingArchive = true
        let library = NSWindow(contentViewController: NSHostingController(rootView:
            InboxView(status: status, inbox: nil, importFile: {}, settings: {})))
        library.isReleasedWhenClosed = false
        library.makeKeyAndOrderFront(nil)
        try await capture(library, "archived", .aqua, size: NSSize(width: 1050, height: 660))
        try await capture(library, "archived-dark", .darkAqua, size: NSSize(width: 820, height: 570))
        precondition(!hasLabel(library, label: "Maintenance…"))
        try await reader.inspected(selected, copy: saved, result: nil)
        await status.refreshArchives()
        status.inboxControls.filter = .quarantine
        try await capture(library, "archive-quarantine", .darkAqua, size: NSSize(width: 820, height: 570))
        precondition(status.records[selected.id]?.check == .quarantine)
        status.setResolved(true, for: selected.id)
        status.setResolved(false, for: selected.id)
        precondition(!status.working && status.records[selected.id]?.decision == .active)
        guard let quarantined = submissionTable(library.contentView!), quarantined.numberOfRows == 1
        else { fatalError("Expected exactly one quarantined submission") }
        quarantined.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        try await capture(library, "quarantine-detail", .aqua, size: NSSize(width: 1050, height: 660))
        precondition(hasLabel(library, label: "Quarantined"))
        precondition(hasLabel(library, label: "Inspection was blocked. No successful validation is recorded."))
        status.inboxControls.filter = .pending
        try await capture(library, "archive-filtered", .darkAqua, size: NSSize(width: 820, height: 570))
        precondition(submissionTable(library.contentView!) == nil)
        precondition(!hasLabel(library, label: "Inspection was blocked. No successful validation is recorded."))
        library.close()
        library.contentViewController = nil
        status.showingArchive = false
        status.pause()
        precondition(!status.monitoring && defaults.object(forKey: "WsprryPiMonitoring") == nil)
        try Data("back".utf8).write(to: cipher)
        try await Task.sleep(for: .seconds(1))
        precondition(status.candidates.isEmpty)
        status.checkBeta()
        while status.working { await Task.yield() }
        precondition(status.candidates.count == 1 && !status.monitoring)
        precondition(status.records[status.candidates[0].id]?.check == .unchecked)
        precondition(status.records[selected.id]?.check == .quarantine)
        board.clearContents()
        board.setString("unchanged", forType: .string)
        let refreshed = try await reader.maintenance()
        _ = await status.perform(selected.id, refreshed, reader: reader, reveal: false, valid: { true }, pasteboard: board)
        precondition(board.string(forType: .string) == "unchanged")
        let replacementID = status.candidates[0].id
        // Simulate an account switch before reopening the exclusive test store.
        let key = "LocalIncoming." + reader.namespace
        let mapping = defaults.data(forKey: key)!
        status.inboxControls.query = "example.invalid"
        defaults.removeObject(forKey: key)
        precondition(!status.validateBinding() && status.records.isEmpty && status.archives.isEmpty)
        precondition(status.inboxControls.query.isEmpty)
        defaults.set(mapping, forKey: key)
        return replacementID
    }

    private static func checkLive(_ live: Application, _ defaults: UserDefaults) async {
        let key = "WsprryPiMonitoring"
        let configKey = "WsprryPiBetaReader"
        defaults.set(["account": "synthetic"], forKey: configKey)
        defaults.set("offline-shell", forKey: key)
        let demo = DropboxStatus(demo: true, root: .temporaryDirectory, defaults: defaults)
        demo.prepareBeta()
        demo.checkBeta()
        demo.pause()
        precondition(defaults.string(forKey: key) == "offline-shell" && !demo.monitoring && !demo.working)
        let status = live.dropbox
        live.finishLaunch(atLogin: true)
        precondition(live.mainWindow == nil && live.inbox == nil)
        live.showInbox()
        let window = live.mainWindow!
        try! await capture(window, "setup", .aqua, size: NSSize(width: 820, height: 570))
        precondition(!status.configured && !status.canCheck && !status.checking)
        let issue = DirectCandidate.synthetic(stem: "42-issue")
        let follow = DirectCandidate.synthetic(stem: "anonymous-follow")
        let other = DirectCandidate.synthetic(stem: "anonymous-other")
        let pairs = [issue, follow, other]
        var checks = 0
        var opened = [UUID]()
        var response: SyncStatus = .current(downloaded: 0, unmatched: 0)
        var items = [DirectCandidate]()
        status.simulatedCheck = {
            checks += 1
            return (response, items)
        }
        status.simulatedReview = { opened.append($0.id) }
        func finish() async {
            while status.working { await Task.yield() }
        }
        status.prepareBeta()
        await finish()
        precondition(checks == 1 && status.monitoring)
        live.toggle()
        let menu = NSMenu()
        live.menuNeedsUpdate(menu)
        let index = menu.indexOfItem(withTarget: live, andAction: #selector(check))
        precondition(index >= 0 && menu.items[index].keyEquivalent == "r")
        menu.performActionForItem(at: index)
        live.check()
        await finish()
        precondition(checks == 2 && status.summary == "No submissions" && !status.monitoring)
        status.inboxControls.filter = .pi
        try! await capture(window, "empty-pi", .aqua, size: NSSize(width: 1050, height: 660))
        precondition(hasLabel(window, label: "Import Submission…") && !hasLabel(window, label: "No submissions"))
        try! await capture(window, "empty-pi-dark", .darkAqua, size: NSSize(width: 820, height: 570))
        status.inboxControls.filter = .all
        live.toggle()
        await finish()
        precondition(status.monitoring)
        response = .current(downloaded: 0, unmatched: 1)
        live.check()
        await finish()
        precondition(status.summary.contains("awaiting"))
        response = .review
        live.check()
        await finish()
        precondition(status.summary.contains("Check intake"))
        items = pairs
        status.resumeIfMonitoring()
        await finish()
        precondition(status.candidates.count == 3 && issue.issue == "42" && follow.issue == nil)
        var book = SupportBook()
        var record = Concern()
        let invitation = UUID()
        record.invitations = [invitation]
        record.name = "Alex Smith"
        record.callsign = "K0ABC"
        record.email = "alex@example.invalid"
        record.issue = "42"
        book.records = [record]
        status.updateDetails(book, links: [follow.stem: invitation])
        let row = InboxRow(follow, details: status.pinDetails)
        let passed = QueueRow(row, record: InboxRecord(first: 123, check: .passed, decision: .active, canChangeResolution: true))
        precondition(passed.matches(.review) && passed.matches(.pi) && !passed.matches(.qr))
        precondition(passed.received == Date(timeIntervalSince1970: 123))
        precondition(passed.checks.map { $0.1 } == ["Matched", "Successful", "Passed"])
        precondition(QueueRow(row, record: InboxRecord(first: 123, check: .passed, decision: .resolved, canChangeResolution: true)).matches(.resolved))
        precondition(QueueRow(row, record: nil).matches(.pending))
        precondition(row.inboxTitle == "PIN submission · #42" && row.person == "Alex Smith · K0ABC")
        precondition(row.links.map(\.id.absoluteString) == [
            "https://github.com/WsprryPi/WsprryPi/issues/42", "mailto:alex@example.invalid"
        ])
        precondition(InboxRow(issue, details: status.pinDetails).links.count == 1)
        precondition(InboxRow(other, details: status.pinDetails).links.isEmpty)
        var emailOnly = record
        emailOnly.issue = ""
        emailOnly.email = "alex+radio@example.invalid"
        precondition(SubmissionLink.destinations(issue: nil, invitation: emailOnly).first?.id.absoluteString == "mailto:alex%2Bradio@example.invalid")
        emailOnly.email = "alex@example.invalid?bcc=other@example.invalid"
        precondition(SubmissionLink.destinations(issue: nil, invitation: emailOnly).isEmpty)
        precondition(row.email == record.email && InboxRow(issue, details: status.pinDetails).email.isEmpty)
        precondition(InboxRow(other, details: status.pinDetails).person.isEmpty)
        try! await capture(window, "live", .aqua, size: NSSize(width: 830, height: 570))
        status.inboxControls.filter = .pending
        status.inboxControls.contacts = true
        status.inboxControls.query = "K0ABC"
        try! await capture(window, "live-contacts", .aqua, size: NSSize(width: 820, height: 570))
        precondition(submissionTable(window.contentView!)?.numberOfRows == 1)
        status.inboxControls.query = ""
        status.inboxControls.filter = .qr
        try! await capture(window, "live-qr", .darkAqua, size: NSSize(width: 820, height: 570))
        precondition(hasLabel(window, label: "Import Submission…") && opened.isEmpty)
        status.inboxControls.contacts = false
        status.inboxControls.filter = .all
        try! await capture(window, "live-reset", .aqua, size: NSSize(width: 830, height: 570))
        let table = submissionTable(window.contentView!)!
        let originalBounds = table.convert(table.bounds, to: nil)
        status.showFeedback("Submission link copied.", duration: .milliseconds(300))
        try! await Task.sleep(for: .milliseconds(100))
        status.showFeedback("Moved both files to Trash.", duration: .seconds(1))
        try! await capture(window, "live-feedback", .aqua, size: NSSize(width: 830, height: 570))
        precondition(hasLabel(window, label: "Moved both files to Trash."))
        precondition(table.convert(table.bounds, to: nil) == originalBounds)
        try! await Task.sleep(for: .milliseconds(700))
        precondition(status.actionMessage.isEmpty && hasLabel(window, label: status.monitorLabel))
        precondition(table.convert(table.bounds, to: nil) == originalBounds)
        precondition(table.numberOfRows == 3 && window.makeFirstResponder(table))
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        try! await Task.sleep(for: .milliseconds(100))
        precondition(table.selectedRow == 0)
        try! await capture(window, "live-detail", .darkAqua, size: NSSize(width: 1050, height: 660))
        let shortcut = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                        windowNumber: window.windowNumber, context: nil,
                                        characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
        precondition(window.performKeyEquivalent(with: shortcut))
        precondition(opened == [issue.id])
        for item in status.candidates.dropFirst() { status.review(item) }
        precondition(opened == pairs.map(\.id))
        window.close()
        items.reverse()
        live.check()
        live.toggle()
        await finish()
        precondition(defaults.string(forKey: key) == nil)
        precondition(!status.monitoring && status.candidates.map(\.id) == items.map(\.id))
        let relaunched = DropboxStatus(demo: false, root: .temporaryDirectory, defaults: defaults)
        relaunched.simulatedCheck = { fatalError("Unexpected paused scan") }
        relaunched.prepareBeta()
        precondition(!relaunched.monitoring && !relaunched.working)
        let history = MaintenanceReport.fixture()
        let keyURL = try! history.link(for: history.rows[0].id)
        let url = URL(string: keyURL.text)!
        var routes = SubmissionRoutes()
        precondition(routes.receive([url]) == nil)
        precondition(routes.receive([url]) == nil)
        let cold = routes.start()
        precondition(cold == keyURL.text && routes.start() == nil)
        precondition(routes.receive([url, url]) == "")
        precondition(SubmissionLinkToken(keyURL.text + "?delete") == nil)
        demo.follow(keyURL.text)
        precondition(!demo.monitoring && !demo.working)
        live.showInbox()
        try! await capture(window, "live-dark", .darkAqua, size: NSSize(width: 820, height: 570))
        response = .more
        live.check()
        status.review(issue)
        await finish()
        precondition(status.candidates.isEmpty && status.summary.contains("pending") && opened.count == 3)
        status.resume()
        await finish()
        response = .offline
        live.check()
        await finish()
        precondition(status.failed && status.monitoring)
        response = .authorization
        live.check()
        await finish()
        precondition(status.failed && !status.monitoring && status.candidates.isEmpty)
        response = .review
        items = [other]
        status.resume()
        await finish()
        status.review(issue)
        precondition(!status.failed && opened.count == 3)
        live.toggle()
        let fake = TestAlerts()
        fake.state = .blocked
        let preferences = PacketAlerts(client: fake, defaults: defaults, root: URL(filePath: FileManager.default.currentDirectoryPath))
        status.alerts = preferences
        preferences.change(true)
        await preferences.settle()
        live.settings()
        try! await capture(live.preferences!, "alerts", .aqua, size: NSSize(width: 600, height: 390))
        try! await capture(live.preferences!, "alerts-dark", .darkAqua, size: NSSize(width: 540, height: 370))
        precondition(hasLabel(live.preferences!, label: "Notify me of new packets"))
        let accounts = NSWindow(contentViewController: NSHostingController(rootView: DropboxAccounts(status: status, reviewer: live.inspector.reviewer)))
        accounts.title = "Accounts"
        accounts.isReleasedWhenClosed = false
        accounts.makeKeyAndOrderFront(nil)
        try! await capture(accounts, "beta", .aqua, size: NSSize(width: 550, height: 350))
        try! await capture(accounts, "beta-dark", .darkAqua, size: NSSize(width: 510, height: 340))
        accounts.close()
        live.preferences?.close()
        status.simulatedCheck = {
            defaults.set(["account": "replacement"], forKey: configKey)
            return (.review, pairs)
        }
        live.check()
        await finish()
        precondition(status.unavailable && !status.monitoring && status.candidates.isEmpty && status.lastCheck == nil)
        status.review(other)
        precondition(opened.count == 3)
        window.close()
    }

    private static func makeZIP(_ output: URL) throws -> URL {
        let folder = output.appendingPathComponent("Synthetic")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let text = "QRSSMac support summary\n\nApplication-only export\nRuntime diagnostics were skipped."
        try Data(text.utf8).write(to: folder.appendingPathComponent("support-summary.txt"))
        let manifest = """
        {"schema_version":1,"generated_at":"2026-01-01T00:00:00Z","app_version":"test","bundle_mode":"app_only",
         "runtime_export":{"attempted":false,"succeeded":false},"app_enrichment_succeeded":true,
         "selected_configuration":{"selected":false,"source_exists":false,"included":false,"status":"skipped"},
         "artifacts":[
          {"owner":"app","requirement":"required","logical_name":"support_summary","status":"included","bundle_path":"support-summary.txt"},
          {"owner":"app","requirement":"required","logical_name":"support_bundle_manifest","status":"included","bundle_path":"support-bundle-manifest.json"},
          {"owner":"app","requirement":"conditional","logical_name":"selected_configuration","status":"skipped"}]}
        """
        try Data(manifest.utf8).write(to: folder.appendingPathComponent("support-bundle-manifest.json"))
        let zip = output.appendingPathComponent("Synthetic.zip")
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        task.arguments = ["-c", "-k", "--keepParent", folder.path, zip.path]
        try task.run()
        task.waitUntilExit()
        precondition(task.terminationStatus == 0)
        return zip
    }

    private static func submissionTable(_ view: NSView) -> NSTableView? {
        if let table = view as? NSTableView, table.tableColumns.count == 4 { return table }
        for child in view.subviews {
            if let found = submissionTable(child) { return found }
        }
        return nil
    }

    private static func hasLabel(_ element: Any, label: String = InspectionReport.warning, depth: Int = 0) -> Bool {
        guard depth < 24, let node = element as? NSObject else { return false }
        func attribute(_ key: String) -> Any? {
            node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil
        }
        // SwiftUI exposes accessibility selectors on nodes that may not formally
        // conform to NSAccessibilityProtocol. Query the rendered label directly.
        if attribute("accessibilityLabel") as? String == label { return true }
        if label != InspectionReport.warning {
            if attribute("accessibilityValue") as? String == label { return true }
            if attribute("accessibilityTitle") as? String == label { return true }
            if let title = attribute("accessibilityTitleUIElement") as? NSObject,
               title.responds(to: NSSelectorFromString("accessibilityValue")),
               title.value(forKey: "accessibilityValue") as? String == label { return true }
        }
        let children = attribute("accessibilityChildren") as? [Any] ?? []
        return children.contains { hasLabel($0, label: label, depth: depth + 1) }
    }

    private static func capture(_ window: NSWindow, _ name: String, _ appearance: NSAppearance.Name,
                                size: NSSize) async throws {
        window.appearance = NSAppearance(named: appearance)
        window.setContentSize(size)
        try! await Task.sleep(for: .milliseconds(450))
        guard let view = window.contentView else { fatalError("Missing content") }
        view.layoutSubtreeIfNeeded()
        if name == "inventory" || name == "preview" {
            precondition(hasLabel(window), "Missing accessible archive warning")
        }
        let bounds = view.bounds
        print(name, bounds.size, window.backingScaleFactor, window.windowNumber)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-x", "-o", "-l", String(window.windowNumber), name + ".png"]
        try process.run()
        process.waitUntilExit()
        precondition(process.terminationStatus == 0)
    }
}
#endif

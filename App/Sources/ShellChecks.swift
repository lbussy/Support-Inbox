#if DEBUG
import SwiftUI
import ServiceManagement
import InboxSamples
import IntakeCore

@MainActor private final class TestLogin: LoginService {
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
    static func runChecks(_ app: NSApplication) {
        DispatchQueue.global().asyncAfter(deadline: .now() + 30) {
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
            @MainActor func submissionTable(_ view: NSView) -> NSTableView? {
                if let table = view as? NSTableView, table.tableColumns.count == 4 { return table }
                for child in view.subviews {
                    if let found = submissionTable(child) { return found }
                }
                return nil
            }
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
            precondition(!window.isVisible)
            invoke(#selector(showInbox))
            precondition(window.isVisible && delegate.mainWindow === window)
            invoke(#selector(check))
            invoke(#selector(toggle))
            precondition(inbox.paused && !inbox.busy)
            invoke(#selector(toggle))
            precondition(!inbox.paused)
            invoke(#selector(showActivity))
            precondition(delegate.activity?.isVisible == true)
            delegate.activity?.close()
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
            delegate.dropbox.configured = true
            try! await capture(accounts, "beta", .aqua, size: NSSize(width: 550, height: 350))
            try! await capture(accounts, "beta-dark", .darkAqua, size: NSSize(width: 510, height: 340))
            delegate.dropbox.configured = false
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
            invoke(#selector(showInspection))
            guard let inspection = delegate.inspection else { fatalError("Missing inspection window") }
            try! await capture(inspection, "inspection-empty", .aqua, size: NSSize(width: 760, height: 480))
            let sample = try! makeZIP(output)
            delegate.inspector.load([sample])
            while delegate.inspector.busy { try! await Task.sleep(for: .milliseconds(20)) }
            precondition(delegate.inspector.report?.entries.count == 2)
            precondition(delegate.inspector.selected == nil)
            try! await capture(inspection, "inventory", .aqua, size: NSSize(width: 910, height: 560))
            delegate.inspector.selected = "support-summary.txt"
            try! await capture(inspection, "preview", .darkAqua, size: NSSize(width: 760, height: 480))
            let invalid = output.appendingPathComponent("broken.zip")
            try! Data("synthetic".utf8).write(to: invalid)
            delegate.inspector.load([invalid])
            while delegate.inspector.busy { try! await Task.sleep(for: .milliseconds(20)) }
            precondition(delegate.inspector.blocked && delegate.inspector.report == nil)
            try! await capture(inspection, "blocked", .aqua, size: NSSize(width: 760, height: 480))
            inspection.close()
            precondition(delegate.inspector.message == nil)
            print("Shell checks passed")
            invoke(#selector(quit))
        }
        withExtendedLifetime(delegate) { app.run() }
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

    private static func capture(_ window: NSWindow, _ name: String, _ appearance: NSAppearance.Name,
                                size: NSSize) async throws {
        window.appearance = NSAppearance(named: appearance)
        window.setContentSize(size)
        try! await Task.sleep(for: .milliseconds(450))
        guard let view = window.contentView else { fatalError("Missing content") }
        view.layoutSubtreeIfNeeded()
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

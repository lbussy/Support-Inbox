import IntakeSecurity
import AppKit
import SwiftUI
import OSLog
import IntakeCore
import DropboxIntegration
import InboxSamples

@main
@MainActor
final class Application: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "SupportInbox", category: "Lifecycle")
    private(set) var item: NSStatusItem!
    private(set) var mainWindow: NSWindow?
    private(set) var preferences: NSWindow?
    private(set) var activity: NSWindow?
    // Minimized and hidden windows still belong in the Dock.
    private var openWindows = Set<ObjectIdentifier>()
    private var lockFD: Int32 = -1
    private(set) var inspection: NSWindow?
    let dropbox: DropboxStatus
    let inspector: InspectionModel
    let inbox: Inbox?
    let login: Login

    init(inbox: Inbox? = nil, login: Login, defaults: UserDefaults = .standard,
         inspectionRoot: URL = URL.applicationSupportDirectory.appendingPathComponent("Support Inbox")) {
        dropbox = DropboxStatus(demo: inbox != nil, root: inspectionRoot.deletingLastPathComponent()
            .appendingPathComponent("Support Inbox Dropbox Samples v4"), defaults: defaults)
        inspector = InspectionModel(root: inspectionRoot)
        self.inbox = inbox
        self.login = login
        super.init()
        dropbox.reviewBusy = { [weak self] in self?.inspector.busy ?? true }
        inspector.onInspection = { [weak self] in
            Task { await self?.dropbox.refreshArchives() }
        }
        inspector.onInvitation = { [weak self] id, item in self?.dropbox.rememberInvitation(id, for: item) }
        dropbox.invalidateReview = { [weak self] live, saved in self?.inspector.invalidateDirect(live: live, saved: saved) }
        dropbox.openReview = { [weak self] reader, item, retained in
            guard let self, self.inbox == nil else { return }
            self.showInspection()
            self.inspector.load([], direct: (reader, item), retained: retained)
        }
    }

    static func main() {
        if CommandLine.arguments.dropFirst().first == "--decode-static-png" {
            do { try StaticArtwork.runWorker() } catch { exit(1) }
            return
        }
        let app = NSApplication.shared
        let probes = CommandLine.arguments.dropFirst().filter {
            $0 == "--check-external-projects" || $0 == "--shell-check"
        }
        if let probe = probes.first {
            #if DEBUG
            guard probes.count == 1,
                ["INBOX_SYNTHETIC_PAIRS", "INBOX_TEST_AGE", "INBOX_TEST_PIN"].allSatisfy({
                    ProcessInfo.processInfo.environment[$0]?.isEmpty == false
                })
            else {
                FileHandle.standardError.write(Data("Choose one check and prepare the offline fixtures first.\n".utf8))
                exit(2)
            }
            if probe == "--shell-check" { runChecks(app) } else { runProjectChecks() }
            return
            #else
            FileHandle.standardError.write(Data("These checks require a Debug build.\n".utf8))
            exit(2)
            #endif
        }
        let demo = CommandLine.arguments.contains("--demo")
        let delegate = Application(inbox: demo ? Inbox(items: Samples.cases(), source: LocalSamples(
            root: URL.applicationSupportDirectory.appendingPathComponent("Support Inbox Samples"))) : nil, login: Login())
        if !demo {
            delegate.dropbox.alerts = PacketAlerts(client: MacAlerts(), defaults: .standard,
                root: URL.applicationSupportDirectory.appendingPathComponent("Support Inbox Alerts"))
            delegate.dropbox.alerts?.refresh()
        }
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func acquireLock() -> Bool {
        let path = (CommandLine.arguments.contains("--shell-check") ? URL.temporaryDirectory : URL.cachesDirectory)
            .appendingPathComponent(".local.development.SupportInbox.lock")
        guard lockFD < 0 else { return false }
        let descriptor = open(path.path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard descriptor >= 0 else { return false }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            close(descriptor)
            return false
        }
        lockFD = descriptor
        return true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard acquireLock() else {
            log.error("Could not acquire the single-instance lock")
            #if DEBUG
            if CommandLine.arguments.contains("--shell-check") {
                FileHandle.standardError.write(Data("Shell check could not acquire the single-instance lock.\n".utf8))
                exit(1)
            }
            #endif
            NSApp.terminate(nil)
            return
        }
        NSApp.setActivationPolicy(.accessory)
        if inbox == nil && !CommandLine.arguments.contains("--shell-check") {
            dropbox.prepareBeta()
            dropbox.standardReviewer = inspector.reviewer
            dropbox.startDiscovery()
            let center = DistributedNotificationCenter.default()
            center.addObserver(self, selector: #selector(lockReview), name: .init("com.apple.screenIsLocked"), object: nil)
            center.addObserver(self, selector: #selector(unlockReview), name: .init("com.apple.screenIsUnlocked"), object: nil)
        }
        installMenus()
        updateIcon()
        if let inbox {
            Task { await inbox.restoreHistory() }
            inbox.monitor()
            dropbox.refresh()
            observeChecks()
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(wake),
            name: NSWorkspace.didWakeNotification, object: nil)
        log.info("Support Inbox started")
        let event = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        finishLaunch(atLogin: atLogin)
        if let pending = routes.start() { navigate(pending) }
    }

    private var routes = SubmissionRoutes()

    func application(_ application: NSApplication, open urls: [URL]) {
        guard inbox == nil, !CommandLine.arguments.contains("--shell-check") else { return }
        if let route = routes.receive(urls) { navigate(route) }
    }

    private func navigate(_ text: String) {
        guard lockFD >= 0, inbox == nil else { return }
        showInbox()
        guard mainWindow?.attachedSheet == nil, !inspector.busy else {
            dropbox.actionMessage = "Finish the current task and open the link again."
            return
        }
        dropbox.follow(text)
    }

    func finishLaunch(atLogin: Bool) {
        if !atLogin { showInbox() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showInbox()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        inbox?.stop()
        if let item { NSStatusBar.system.removeStatusItem(item) }
        if lockFD >= 0 { close(lockFD) }
        log.info("Support Inbox stopped")
    }

    @objc private func lockReview() { dropbox.lockStandardReview() }
    @objc private func unlockReview() { dropbox.unlockStandardReview() }

    @objc private func wake() {
        dropbox.scanParent()
        dropbox.resumeIfMonitoring()
        if let inbox, !inbox.paused { dropbox.refresh() }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        dropbox.validateBinding()
        dropbox.alerts?.refresh()
    }

    private func observeChecks() {
        withObservationTracking {
            _ = inbox?.lastCheck
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.dropbox.refresh()
                self?.observeChecks()
            }
        }
    }

    private func updateIcon() {
        withObservationTracking {
            let symbol: String
            let label: String
            if let inbox {
                symbol = inbox.busy ? "arrow.triangle.2.circlepath" :
                    inbox.paused ? "pause.circle" : inbox.failed ? "exclamationmark.triangle" : "tray.full"
                label = "Support Inbox Demo — " + inbox.status
            } else {
                symbol = dropbox.icon
                label = "Support Inbox — " + dropbox.summary
            }
            item.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
            item.button?.setAccessibilityLabel(label)
            item.button?.toolTip = label
        } onChange: { [weak self] in
            Task { @MainActor in self?.updateIcon() }
        }
    }

    private func installMenus() {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let status = NSMenu()
        status.delegate = self
        item.menu = status
        let bar = NSMenu()
        let app = NSMenu()
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = app
        app.addItem(command("Open Support Inbox", #selector(showInbox), "1"))
        if inbox == nil {
            app.addItem(command("Import Submission…", #selector(importFile), "o"))
            app.addItem(command("Show Inspection", #selector(showInspection), "2"))
        }
        app.addItem(command("Settings…", #selector(settings), ","))
        app.addItem(command(inbox == nil ? "Check Now" : "Check Samples Now", #selector(check), "r"))
        app.addItem(command("View Activity", #selector(showActivity), "l"))
        app.addItem(.separator())
        app.addItem(command("Quit Support Inbox", #selector(quit), "q"))
        let window = NSMenu(title: "Window")
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = window
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let edit = NSMenu(title: "Edit")
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
        for (title, key, action) in [("Cut", "x", #selector(NSText.cut(_:))), ("Copy", "c", #selector(NSText.copy(_:))),
                                     ("Paste", "v", #selector(NSText.paste(_:))), ("Select All", "a", #selector(NSText.selectAll(_:)))] {
            edit.addItem(withTitle: title, action: action, keyEquivalent: key)
        }
        NSApp.mainMenu = bar
    }

    private func command(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
        entry.target = self
        return entry
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.autoenablesItems = false
        func info(_ title: String) {
            menu.addItem(withTitle: title, action: nil, keyEquivalent: "").isEnabled = false
        }
        if let inbox {
            info("Demo · " + inbox.status)
            info("Last sample check: " + (inbox.lastCheck?.formatted() ?? "Never"))
            for project in [Folder.pi, .qr] {
                let count = inbox.contents(project).filter { $0.folder == .review }.count
                info("\(project.rawValue) · \(count) for review")
            }
            info("\(inbox.contents(.quarantine).count) in quarantine")
        } else {
            info(dropbox.summary)
            info(dropbox.lastCheckLabel)
            info(dropbox.monitorLabel)
        }
        menu.addItem(.separator())
        menu.addItem(command("Open Support Inbox", #selector(showInbox), "1"))
        if inbox == nil {
            menu.addItem(command("Import Submission…", #selector(importFile), "o"))
            menu.addItem(command("Show Inspection", #selector(showInspection), "2"))
        }
        let refresh = command(inbox == nil ? "Check Now" : "Check Samples Now", #selector(check), "r")
        refresh.isEnabled = inbox.map { !$0.busy } ?? dropbox.canCheckInbox
        menu.addItem(refresh)
        let monitor = command((inbox?.paused ?? !dropbox.monitoring) ? "Resume Monitoring" : "Pause Monitoring", #selector(toggle))
        monitor.isEnabled = inbox != nil || dropbox.monitoring || dropbox.canCheck
        menu.addItem(monitor)
        menu.addItem(.separator())
        menu.addItem(command("Settings…", #selector(settings), ","))
        menu.addItem(command("View Activity", #selector(showActivity), "l"))
        menu.addItem(command("Quit Support Inbox", #selector(quit), "q"))
    }

    private func window<V: View>(_ title: String, size: NSSize, view: V) -> NSWindow {
        let result = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        result.title = inbox == nil ? title : title + " — Demo"
        result.delegate = self
        result.isRestorable = false
        result.isReleasedWhenClosed = false
        result.contentViewController = NSHostingController(rootView: view)
        result.setContentSize(size)
        result.center()
        return result
    }

    private func present(_ window: NSWindow?) {
        guard let window else { return }
        openWindows.insert(ObjectIdentifier(window))
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        NSApp.activate(ignoringOtherApps: true)
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }

    @objc func showInbox() {
        if mainWindow == nil {
            mainWindow = window("Support Inbox", size: .init(width: 1050, height: 660),
                                view: InboxView(status: dropbox, inbox: inbox,
                                                importFile: { [weak self] in self?.importFile() },
                                                settings: { [weak self] in self?.settings() }))
        }
        present(mainWindow)
    }

    @objc func showInspection() {
        guard inbox == nil else { return }
        if inspection == nil {
            inspection = window("Support Inbox — Inspection", size: .init(width: 910, height: 560),
                                view: InspectionView(model: inspector))
        }
        present(inspection)
    }

    @objc func importFile() {
        guard inbox == nil else { return }
        showInspection()
        inspector.choose()
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        if window === inspection { inspector.clear() }
        if openWindows.remove(ObjectIdentifier(window)) != nil && openWindows.isEmpty {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    @objc func settings() {
        if inbox == nil { login.refresh() }
        if preferences == nil {
            preferences = window("Settings", size: .init(width: 600, height: 390),
                                 view: Preferences(inbox: inbox, login: login, dropbox: dropbox, inspector: inspector))
        }
        present(preferences)
    }

    @objc func showActivity() {
        if activity == nil {
            if let inbox {
                activity = window("Sample Activity", size: .init(width: 440, height: 300), view: Activity(inbox: inbox))
            } else {
                activity = window("WsprryPi Activity", size: .init(width: 440, height: 300),
                                  view: LiveActivity(status: dropbox))
            }
        }
        present(activity)
    }

    @objc func check() {
        if let inbox { inbox.check() } else { dropbox.checkInbox() }
    }
    @objc func toggle() {
        if let inbox { inbox.toggleMonitoring() }
        else if dropbox.monitoring { dropbox.pause() }
        else { dropbox.resume() }
    }
    @objc func quit() { NSApp.terminate(nil) }
}

// A launch may deliver its URL before the single-instance lock and reader exist.
// Keep only the latest bounded locator. Never queue an executable command.
struct SubmissionRoutes {
    private var ready = false
    private var pending: String?

    mutating func receive(_ urls: [URL]) -> String? {
        let raw = urls.count == 1 ? urls[0].absoluteString : ""
        let value = raw.utf8.count <= 128 ? raw : ""
        if ready { return value }
        pending = value
        return nil
    }

    mutating func start() -> String? {
        ready = true
        defer { pending = nil }
        return pending
    }
}

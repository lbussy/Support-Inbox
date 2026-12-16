import AppKit
import SwiftUI
import OSLog
import IntakeCore
import InboxSamples

@main
@MainActor
final class Application: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "SupportInbox", category: "Lifecycle")
    private(set) var item: NSStatusItem!
    private(set) var mainWindow: NSWindow?
    private(set) var preferences: NSWindow?
    private(set) var activity: NSWindow?
    private var lockFD: Int32 = -1
    private(set) var inspection: NSWindow?
    let dropbox: DropboxStatus
    let inspector: InspectionModel
    let inbox: Inbox
    let login: Login

    init(inbox: Inbox, login: Login, inspectionRoot: URL = URL.applicationSupportDirectory.appendingPathComponent("Support Inbox")) {
        dropbox = DropboxStatus(root: inspectionRoot.deletingLastPathComponent()
            .appendingPathComponent("Support Inbox Dropbox Samples v4"))
        inspector = InspectionModel(root: inspectionRoot)
        self.inbox = inbox
        self.login = login
    }

    static func main() {
        let app = NSApplication.shared
        #if DEBUG
        if CommandLine.arguments.contains("--shell-check") {
            runChecks(app)
            return
        }
        #endif
        let root = URL.applicationSupportDirectory.appendingPathComponent("Support Inbox Samples", isDirectory: true)
        let delegate = Application(inbox: Inbox(items: Samples.cases(), source: LocalSamples(root: root)), login: Login())
        delegate.dropbox.openReview = { [weak delegate] reader, item in
            delegate?.showInspection()
            delegate?.inspector.load([], direct: (reader, item))
        }
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func acquireLock() -> Bool {
        let path = URL.cachesDirectory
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
        if !CommandLine.arguments.contains("--shell-check") {
            dropbox.prepareBeta()
        }
        installMenus()
        updateIcon()
        Task { await inbox.restoreHistory() }
        inbox.monitor()
        dropbox.refresh()
        observeChecks()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(wake),
            name: NSWorkspace.didWakeNotification, object: nil)
        log.info("Sample monitoring started")
        let event = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        finishLaunch(atLogin: atLogin)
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
        inbox.stop()
        if let item { NSStatusBar.system.removeStatusItem(item) }
        if lockFD >= 0 { close(lockFD) }
        log.info("Sample monitoring stopped")
    }

    @objc private func wake() {
        dropbox.resumeIfMonitoring()
        if !inbox.paused { dropbox.refresh() }
    }

    private func observeChecks() {
        withObservationTracking {
            _ = inbox.lastCheck
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.dropbox.refresh()
                self?.observeChecks()
            }
        }
    }

    private func updateIcon() {
        withObservationTracking {
            let symbol = inbox.busy ? "arrow.triangle.2.circlepath" :
                inbox.paused ? "pause.circle" : inbox.failed ? "exclamationmark.triangle" : "tray.full"
            let label = "Support Inbox — " + inbox.status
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
        app.addItem(command("Import Submission…", #selector(importFile), "o"))
        app.addItem(command("Show Inspection", #selector(showInspection), "2"))
        app.addItem(command("Settings…", #selector(settings), ","))
        app.addItem(command("Check Samples Now", #selector(check), "r"))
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
        info("Support Inbox · " + inbox.status)
        info("Last sample check: " + (inbox.lastCheck?.formatted() ?? "Never"))
        for project in [Folder.pi, .qr] {
            let count = inbox.contents(project).filter { $0.outcome.folder == .review }.count
            info("\(project.rawValue) · \(count) for review")
        }
        info("\(inbox.contents(.quarantine).count) in quarantine")
        menu.addItem(.separator())
        menu.addItem(command("Open Support Inbox", #selector(showInbox), "1"))
        menu.addItem(command("Import Submission…", #selector(importFile), "o"))
        menu.addItem(command("Show Inspection", #selector(showInspection), "2"))
        let refresh = command("Check Samples Now", #selector(check), "r")
        refresh.isEnabled = !inbox.busy
        menu.addItem(refresh)
        menu.addItem(command(inbox.paused ? "Resume Monitoring" : "Pause Monitoring", #selector(toggle)))
        menu.addItem(.separator())
        menu.addItem(command("Settings…", #selector(settings), ","))
        menu.addItem(command("View Activity", #selector(showActivity), "l"))
        menu.addItem(command("Quit Support Inbox", #selector(quit), "q"))
    }

    private func window<V: View>(_ title: String, size: NSSize, view: V) -> NSWindow {
        let result = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        result.title = title
        result.isReleasedWhenClosed = false
        result.contentViewController = NSHostingController(rootView: view)
        result.setContentSize(size)
        result.center()
        return result
    }

    private func present(_ window: NSWindow?) {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    @objc func showInbox() {
        if mainWindow == nil {
            mainWindow = window("Support Inbox", size: .init(width: 1050, height: 660),
                                view: InboxView(inbox: inbox, importFile: { [weak self] in self?.importFile() },
                                                settings: { [weak self] in self?.settings() }))
        }
        present(mainWindow)
    }

    @objc func showInspection() {
        if inspection == nil {
            inspection = window("Support Inbox — Inspection", size: .init(width: 910, height: 560),
                                view: InspectionView(model: inspector))
            inspection?.delegate = self
            inspection?.isRestorable = false
        }
        present(inspection)
    }

    @objc func importFile() {
        showInspection()
        inspector.choose()
    }

    func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === inspection { inspector.clear() }
    }

    @objc func settings() {
        login.refresh()
        if preferences == nil {
            preferences = window("Settings", size: .init(width: 600, height: 390),
                                 view: Preferences(inbox: inbox, login: login, dropbox: dropbox))
        }
        present(preferences)
    }

    @objc func showActivity() {
        if activity == nil {
            activity = window("Sample Activity", size: .init(width: 440, height: 300),
                              view: Activity(inbox: inbox))
        }
        present(activity)
    }

    @objc func check() { inbox.check() }
    @objc func toggle() { inbox.toggleMonitoring() }
    @objc func quit() { NSApp.terminate(nil) }
}

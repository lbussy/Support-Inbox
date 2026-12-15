import SwiftUI
import ServiceManagement
import IntakeCore

@MainActor
protocol LoginService {
    var status: SMAppService.Status { get }
    func enable() throws
    func disable() async throws
}

struct SystemLogin: LoginService {
    var status: SMAppService.Status { SMAppService.mainApp.status }
    func enable() throws { try SMAppService.mainApp.register() }
    func disable() async throws { try await SMAppService.mainApp.unregister() }
}

@MainActor @Observable
final class Login {
    private let service: any LoginService
    private(set) var status: SMAppService.Status = .notRegistered
    private(set) var changing = false
    private(set) var error: String?

    init(service: any LoginService = SystemLogin()) {
        self.service = service
    }

    func refresh() { status = service.status }

    func change(_ enabled: Bool) {
        guard !changing else { return }
        changing = true
        error = nil
        Task {
            defer { refresh(); changing = false }
            do {
                if enabled { try service.enable() }
                else { try await service.disable() }
            } catch {
                self.error = "Couldn’t change the login item. Check the app location and Login Items in System Settings."
            }
        }
    }
}

struct Preferences: View {
    let inbox: Inbox
    let login: Login

    var body: some View {
        TabView {
            Form {
                Section {
                    Toggle("Launch at login", isOn: Binding(
                        get: { login.status == .enabled || login.status == .requiresApproval },
                        set: login.change))
                        .disabled(login.changing)
                    if login.status == .requiresApproval {
                        Text("Enable Support Inbox in System Settings to finish setup.")
                    }
                    if login.status == .notFound {
                        Text("macOS can’t find the login item. Check the app installation.")
                    }
                    if let error = login.error { Text(error) }
                    if login.error != nil || login.status == .requiresApproval {
                        Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                    }
                } footer: {
                    Text("This changes your Mac’s login items. At login, Support Inbox starts in the menu bar.").foregroundStyle(Color(nsColor: .labelColor))
                }
                Section {
                    Toggle("Monitor samples every five minutes", isOn: Binding(
                        get: { !inbox.paused }, set: { if $0 == inbox.paused { inbox.toggleMonitoring() } }))
                } footer: {
                    Text("Applies to this session. Closing the inbox leaves the menu bar active.").foregroundStyle(Color(nsColor: .labelColor))
                }
            }.formStyle(.grouped).tabItem { Label("General", systemImage: "gearshape") }
            Form {
                LabeledContent("WsprryPi", value: "Encrypted TAR.GZ")
                LabeledContent("QRSSMac", value: "ZIP and proposed encrypted ZIP")
            }.formStyle(.grouped).tabItem { Label("Projects", systemImage: "folder") }
            note("Accounts", "person.crop.circle", "No connected accounts", "Checks use local samples. Dropbox and Cloudflare are disconnected.")
            note("Security", "lock.shield", "Manual inspection", "Inbox checks are simulated. Encrypted imports require your approval and a configured development identity. Legacy ZIPs remain unverified.")
            StorageView(inbox: inbox).tabItem { Label("Storage", systemImage: "internaldrive") }
        }
        .padding().frame(minWidth: 550, minHeight: 350)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            login.refresh()
        }
    }

    private func note(_ name: String, _ icon: String, _ title: String, _ message: String) -> some View {
        ContentUnavailableView(title, systemImage: icon, description: Text(message).foregroundStyle(Color(nsColor: .labelColor)))
            .tabItem { Label(name, systemImage: icon) }
    }
}

struct StorageView: View {
    let inbox: Inbox

    var body: some View {
        Form {
            Section {
                if let summary = inbox.storage {
                    LabeledContent("Stored sample bytes", value: summary.stored.formatted())
                    LabeledContent("Reserved bytes", value: summary.reserved.formatted())
                    LabeledContent("Outstanding jobs", value: summary.outstanding.formatted())
                    LabeledContent("Unmatched files", value: summary.unmatched.formatted())
                } else {
                    Text("Storage totals unavailable. Check folder permissions and free space, then check samples again.")
                }
            } footer: {
                Text("Totals cover sample jobs at startup or the last check. Manual imports and databases use separate local storage.")
                    .foregroundStyle(Color(nsColor: .labelColor))
            }
        }.formStyle(.grouped)
    }
}

struct Activity: View {
    let inbox: Inbox
    var body: some View {
        List(Array(inbox.activity.enumerated()), id: \.offset) { entry in
            Text(entry.element).padding(.vertical, 4)
        }.frame(minWidth: 330, minHeight: 200)
    }
}

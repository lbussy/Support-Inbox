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
    let inbox: Inbox?
    let login: Login
    let dropbox: DropboxStatus
    let inspector: InspectionModel

    var body: some View {
        if let inbox {
            TabView {
                StorageView(inbox: inbox).tabItem { Label("Sample Storage", systemImage: "internaldrive") }
                DropboxAccounts(status: dropbox).tabItem { Label("Simulation", systemImage: "testtube.2") }
            }.padding()
        } else {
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
                    if let alerts = dropbox.alerts {
                        Section {
                            Toggle("Notify me of new packets", isOn: Binding(
                                get: { alerts.enabled }, set: alerts.change))
                                .accessibilityLabel("Notify me of new packets")
                            if alerts.enabled && !alerts.requesting {
                                if alerts.access == .blocked {
                                    Text("Allow alerts and choose a banner or alert style in System Settings → Notifications → Support Inbox.")
                                } else if alerts.access == .undecided {
                                    Text("Turn this off and on again to request permission.")
                                }
                            }
                        } footer: {
                            Text("Alerts follow successful checks and depend on macOS notification settings.")
                                .foregroundStyle(Color(nsColor: .labelColor))
                        }
                    }
                }.formStyle(.grouped).tabItem { Label("General", systemImage: "gearshape") }
                DropboxAccounts(status: dropbox, reviewer: inspector.reviewer).tabItem { Label("Projects", systemImage: "folder") }
                if let reader = dropbox.reader, UserDefaults.standard.bool(forKey: "WsprryPiInvitationManagement") {
                    Form { InvitationSection(reader: reader, status: dropbox) }
                        .formStyle(.grouped).tabItem { Label("PINs", systemImage: "ticket") }
                }
                note("Security", "lock.shield", "Archive inspection", "All archives remain untrusted, even after review. Folder monitoring reads local files. Decryption requires your approval and a configured identity.")
            }
            .padding().frame(minWidth: 550, minHeight: 350)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                login.refresh()
            }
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
                Text("Totals cover inbox samples only. Dropbox samples, manual imports, and databases use separate local storage.")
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

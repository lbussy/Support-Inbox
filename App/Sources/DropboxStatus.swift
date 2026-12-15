import SwiftUI
import DropboxIntegration

@MainActor @Observable
final class DropboxStatus {
    private let root: URL
    private var source: Discovery?
    private var task: Task<Void, Never>?
    private(set) var pi = SyncStatus.idle
    private(set) var qr = SyncStatus.idle
    private(set) var checked: Date?
    var checking: Bool { task != nil }

    init(root: URL) { self.root = root }

    func refresh() {
        guard !checking else { return }
        task = Task {
            defer { task = nil }
            do {
                let root = root
                let simulation: Discovery
                if let source { simulation = source }
                else {
                    simulation = try await Task.detached { try Discovery.simulation(root: root) }.value
                    source = simulation
                }
                pi = await simulation.sync(.wsprrypi)
                qr = await simulation.sync(.qrssmac)
            } catch {
                pi = .review
                qr = .review
            }
            checked = Date()
        }
    }
}

struct DropboxAccounts: View {
    let status: DropboxStatus

    var body: some View {
        Form {
            Section {
                row("WsprryPi", status.pi)
                row("QRSSMac", status.qr)
                HStack {
                    if let checked = status.checked {
                        Text("Last check \(checked.formatted(date: .omitted, time: .standard))")
                            .monospacedDigit()
                    }
                    Spacer()
                    Button(status.checking ? "Checking…" : "Check Samples Now") { status.refresh() }
                        .disabled(status.checking)
                }
            } header: {
                Label("Dropbox simulation", systemImage: "tray.and.arrow.down")
            } footer: {
                Text("Local samples only. No account is connected. Downloaded pairs still require independent verification.")
                    .foregroundStyle(Color(nsColor: .labelColor))
            }
        }.formStyle(.grouped)
    }

    private func row(_ title: String, _ result: SyncStatus) -> some View {
        LabeledContent(title) {
            switch status.checking ? SyncStatus.checking : result {
            case .idle: Text("Not checked")
            case .checking: Label("Checking…", systemImage: "arrow.triangle.2.circlepath")
            case .more: Label("More changes pending", systemImage: "clock")
            case .offline: Label("Offline · Check again later", systemImage: "wifi.slash")
            case .authorization: Label("Sample access unavailable", systemImage: "lock")
            case .missing: Label("Check intake folder", systemImage: "folder.badge.questionmark")
            case .retry: Label("Retry pending", systemImage: "clock")
            case .review: Label("Check storage and intake files", systemImage: "exclamationmark.triangle")
            case let .current(downloaded, unmatched):
                if unmatched > 0 {
                    Label("\(downloaded) downloaded · \(unmatched) awaiting a match", systemImage: "clock")
                } else {
                    Label("\(downloaded) downloaded", systemImage: "arrow.down.circle")
                }
            }
        }
    }
}

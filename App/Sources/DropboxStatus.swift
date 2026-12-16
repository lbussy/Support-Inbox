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

    var openReview: ((BetaReader, DirectCandidate) -> Void)?
    var betaMessage = "Choose Check Now to reuse an existing grant."
    var configured = false
    var unavailable = false
    private var reader: BetaReader?
    private var betaTask: Task<Void, Never>?
    private var timer: Task<Void, Never>?
    private(set) var candidates = [DirectCandidate]()
    var working: Bool { betaTask != nil }
    var monitoring: Bool { timer != nil }

    func prepareBeta() {
        guard let config = UserDefaults.standard.dictionary(forKey: "WsprryPiBetaReader") else { return }
        configured = true
        guard let app = config["app"] as? String, let account = config["account"] as? String,
              let folder = config["incoming"] as? String, config.count == 3,
              let value = try? BetaReader(root: .applicationSupportDirectory, app: app, account: account, incoming: folder)
        else { unavailable = true; betaMessage = "Check the reader configuration and local storage."; return }
        reader = value
        if UserDefaults.standard.string(forKey: "WsprryPiMonitoring") == value.namespace {
            startTimer(value)
            checkBeta()
        }
    }

    func pause() {
        UserDefaults.standard.removeObject(forKey: "WsprryPiMonitoring")
        timer?.cancel()
        timer = nil
    }

    private func startTimer(_ reader: BetaReader) {
        UserDefaults.standard.set(reader.namespace, forKey: "WsprryPiMonitoring")
        timer = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(300)) } catch { return }
                self?.resumeIfMonitoring()
            }
        }
    }

    func resumeIfMonitoring() {
        if monitoring { checkBeta() }
    }

    func checkBeta(connect: Bool = false, forget: Bool = false) {
        guard let reader, !working else { return }
        candidates = []
        betaMessage = connect ? "Waiting for Dropbox authorization…" : "Checking the reader…"
        betaTask = Task {
            defer { betaTask = nil }
            do {
                if forget {
                    pause()
                    try await reader.disconnect()
                    betaMessage = "Local grant removed. Existing downloads remain on this Mac."
                    return
                }
                if connect {
                    try await reader.connect { url in
                        guard NSWorkspace.shared.open(url) else { throw SyncError.authorization }
                    }
                }
                let (result, items) = try await reader.check()
                switch result {
                case .current(_, let unmatched):
                    betaMessage = "\(unmatched) awaiting a matching file."
                case .review:
                    betaMessage = items.isEmpty ? "Check intake files and local storage." :
                        "Select a downloaded pair for manual inspection."
                case .more: betaMessage = "More changes pending. Check again."
                case .authorization: throw SyncError.authorization
                case .missing: throw SyncError.missing
                case .retry, .offline: throw SyncError.offline
                default: throw SyncError.invalid
                }
                candidates = items
                if !monitoring { startTimer(reader) }
            } catch SyncError.authorization {
                pause()
                betaMessage = "Connect the approved Dropbox reader account."
            } catch SyncError.offline {
                betaMessage = "Dropbox unavailable. Check again later."
            } catch let problem as SyncError {
                pause()
                switch problem {
                case .folderIdentity: betaMessage = "Incoming has a different folder ID or path. Check the reader binding."
                case .storage: betaMessage = "Could not store the reader grant. Check login Keychain access."
                case .missing: betaMessage = "The Incoming folder is missing."
                case .localInventory: betaMessage = "Could not reconcile the Dropbox listing with local storage."
                case .invalid: betaMessage = "Dropbox rejected the request or returned invalid metadata."
                case .changed: betaMessage = "Incoming changed during the check. Verify the folder."
                case .limit: betaMessage = "The Dropbox response exceeded the reader limit. Check the intake folder."
                case .busy: betaMessage = "Another check is running. Try again when it finishes."
                case .throttled: betaMessage = "Dropbox limited requests. Try again later."
                default: betaMessage = "Reader stopped. Check the account and try again."
                }
            } catch {
                pause()
                betaMessage = "Check the approved Incoming folder, reader settings, and local storage."
            }
        }
    }

    func review(_ item: DirectCandidate) {
        if let reader { openReview?(reader, item) }
    }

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
    @State private var confirming = false

    var body: some View {
        Form {
            if status.configured {
                Section {
                    Text(status.betaMessage)
                    HStack {
                        Button("Connect…") { status.checkBeta(connect: true) }
                        Button("Check Now") { status.checkBeta() }
                        if status.monitoring { Button("Pause") { status.pause() } }
                        Button("Forget Grant…") { confirming = true }
                            .confirmationDialog("Remove the local reader grant?", isPresented: $confirming) {
                                Button("Forget Grant", role: .destructive) { status.checkBeta(forget: true) }
                                Button("Cancel", role: .cancel) {}
                            } message: {
                                Text("This stops monitoring and removes the local token. Downloads and Dropbox permissions remain unchanged.")
                            }
                    }.disabled(status.working || status.unavailable)
                    ForEach(status.candidates) { item in
                        Button("Inspect issue #\(item.issue) · \(item.id.uuidString.prefix(8))") { status.review(item) }
                    }
                } header: {
                    Label("WsprryPi beta · Read only", systemImage: "tray.and.arrow.down")
                } footer: {
                    Text(status.unavailable ? "Monitoring is off." : status.monitoring ? "Checking every five minutes. Monitoring resumes at launch until paused." :
                        "Connect or check to start monitoring, including after restart.")
                }
            }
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
                Text("Samples stay on this Mac and use a separate store.")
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

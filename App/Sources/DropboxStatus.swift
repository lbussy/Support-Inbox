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
    private(set) var reader: BetaReader?
    private var betaTask: Task<Void, Never>?
    private var timer: Task<Void, Never>?
    var observation: StorageObservation?
    var observationFailed = false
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
                    observation = nil
                    try await reader.disconnect()
                    betaMessage = "Local grant removed. Existing downloads remain on this Mac."
                    return
                }
                if connect {
                    try await reader.connect { url in
                        guard NSWorkspace.shared.open(url) else { throw SyncError.authorization }
                    }
                }
                do {
                    observation = try await reader.observeStorage()
                    observationFailed = false
                } catch { observationFailed = true }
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
                    if status.observationFailed {
                        Label("Incomplete storage scan. Previous totals may be stale.", systemImage: "exclamationmark.triangle")
                    }
                    if let scan = status.observation {
                        Text("Incoming · \(scan.bytes.formatted()) bytes · \(scan.date.formatted())")
                            .monospacedDigit()
                        if scan.rejected + scan.unknown + scan.partial > 0 {
                            Label("\(scan.partial) partial pairs · \(scan.rejected) rejected · \(scan.unknown) unexpected files included", systemImage: "exclamationmark.triangle")
                        }
                    }
                    ForEach(status.candidates) { item in
                        let label = item.issue.map { "Inspect issue #" + $0 } ?? "Inspect anonymous pair"
                        Button("\(label) · \(item.id.uuidString.prefix(8))") { status.review(item) }
                    }
                } header: {
                    Label("WsprryPi beta · Read only", systemImage: "tray.and.arrow.down")
                } footer: {
                    Text(status.unavailable ? "Monitoring is off." : status.monitoring ? "Checking every five minutes. Monitoring resumes at launch until paused." :
                        "Connect or check to start monitoring, including after restart.")
                }
            }
            if let reader = status.reader, UserDefaults.standard.bool(forKey: "WsprryPiInvitationManagement") {
                InvitationSection(reader: reader, scan: status.observationFailed ? nil : status.observation, status: status)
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

protocol InvitationOperator: Sendable {
    var namespace: String { get }
    func issueInvitation(_ id: UUID) async throws -> String
    func invitationState(_ id: UUID, revoke: Bool) async throws -> String
}

extension BetaReader: InvitationOperator {}

struct InvitationSection: View {
    let reader: any InvitationOperator
    @State private var message = "One encrypted pair per invitation."
    @State private var working = false
    @State private var confirm = false
    @State private var visible = false
    var scan: StorageObservation?
    var status: DropboxStatus?
    @State private var book = SupportBook()
    @State private var draft = Concern()
    @State private var ready = false
    @State private var last: UUID?
    @State private var history: [UploadGrant]?
    @State private var historyDate: Date?
    @State private var allGrants = false

    private var store: BookStore {
        get throws { try BookStore(root: .applicationSupportDirectory, namespace: reader.namespace) }
    }

    private var dirty: Bool {
        draft != (book.records.first { $0.id == draft.id } ?? Concern(id: draft.id))
    }

    private func select(_ item: Concern) {
        draft = item
        last = item.invitations.last
        message = "One encrypted pair per invitation."
    }

    private func persist(_ item: Concern) -> Bool {
        var next = book
        if let index = next.records.firstIndex(where: { $0.id == item.id }) { next.records[index] = item }
        else { next.records.append(item) }
        do {
            try store.save(next, replacing: book)
            book = next
            select(item)
            return true
        } catch {
            message = "Could not save. Check issue digits, field lengths and local storage. No request sent."
            return false
        }
    }

    private func restore() {
        guard !ready else { return }
        #if DEBUG
        if status == nil {
            var example = Concern()
            example.issue = "123"
            example.name = "Sample operator"
            example.invitations = [UUID(), UUID()]
            book.records = [example]
            select(example)
            ready = true
            return
        }
        #endif
        guard status != nil else { return }
        do {
            book = try store.load()
            if let prior = UserDefaults.standard.string(forKey: storageKey).flatMap(UUID.init(uuidString:)),
               !book.records.contains(where: { $0.invitations.contains(prior) }) {
                var old = Concern()
                old.invitations = [prior]
                guard persist(old) else { return }
            }
            select(book.records.last ?? Concern())
            ready = true
        } catch { message = "Cannot open local records. Check file access before creating a PIN." }
    }

    private var editor: some View {
        Group {
            HStack {
                Menu("Local records") {
                    ForEach(book.records.reversed()) { item in
                        Button((item.name.isEmpty ? "Private" : item.name) +
                            (item.issue.isEmpty ? "" : " #"+item.issue) + " · " + item.id.uuidString.prefix(8)) {
                            select(item)
                        }
                    }
                }.disabled(dirty || book.records.isEmpty)
                Button("New") { select(Concern()) }.disabled(dirty)
                Button("Save") {
                    if persist(draft) { message = "Saved on this Mac." }
                }.disabled(!dirty)
                Button("Revert") { select(book.records.first { $0.id == draft.id } ?? Concern()) }.disabled(!dirty)
            }
            LabeledContent("Record", value: String(draft.id.uuidString.prefix(8)))
            TextField("Name or callsign", text: $draft.name)
            TextField("Private contact", text: $draft.contact)
            TextField("Issue number", text: $draft.issue, prompt: Text("Optional · digits only"))
            TextField("Notes", text: $draft.notes, axis: .vertical).lineLimit(1...4)
            Text("Optional local notes. Never enter PINs or credentials. Save before switching records.")
                .font(.callout).foregroundStyle(.secondary)
            if !draft.invitations.isEmpty {
                Picker("Invitation", selection: $last) {
                    ForEach(draft.invitations.reversed(), id: \.self) { id in
                        Text(id.uuidString).tag(Optional(id))
                    }
                }.onChange(of: last) { if !working { message = "Check status for the selected invitation." } }
            }
        }.disabled(working || !ready)
    }

    private var deliveries: some View {
        Group {
            Button("Refresh grant history") {
                working = true
                Task { @MainActor in
                    defer { working = false }
                    do {
                        history = try await status?.reader?.grantHistory()
                        historyDate = Date()
                    } catch { history = nil; message = "Grant history unavailable. Check reader access." }
                }
            }.disabled(working || dirty || status?.reader == nil)
            if !dirty, let history, let historyDate {
                Text("\(history.count) recorded grants · \(historyDate.formatted())")
                Toggle("Include grants outside this record", isOn: $allGrants)
                if let scan {
                    let unlinked = Set(scan.objects.keys).subtracting(history.map(\.stem)).count
                    if unlinked > 0 {
                        Label("\(unlinked) destinations absent from grant history", systemImage: "exclamationmark.triangle")
                    }
                }
                Text("File presence does not establish receipt validity. Earlier grants may be missing.")
                    .font(.callout)
                ForEach(history.reversed().filter { grant in
                    allGrants || (grant.invitation.map { draft.invitations.contains($0) } ?? (grant.issue == draft.issue))
                }, id: \.stem) { grant in
                    VStack(alignment: .leading) {
                        Text(grant.issue.map { "Issue #" + $0 } ?? "Invitation " + String(grant.invitation?.uuidString.prefix(8) ?? ""))
                            .font(.headline)
                        Text(Date(timeIntervalSince1970: Double(grant.issued)/1000).formatted())
                        Text(grant.stem).font(.caption.monospaced()).textSelection(.enabled)
                        Text(scan.map { $0.objects[grant.stem] ?? "No files observed" } ?? "Storage unknown")
                        if let status, let item = status.candidates.first(where: { $0.stem == grant.stem }) {
                            Button("Inspect pair") { status.review(item) }
                        }
                    }
                }
            }
        }
    }
    @State private var confirmRevoke = false

    private var storageKey: String { "LastInvitation." + reader.namespace }

    var body: some View {
        Section {
            editor
            Text(message).accessibilityIdentifier("invitation-result")
            HStack {
                Button("Create PIN…") { confirm = true }
                    .confirmationDialog("Create a single-use PIN valid for 24 hours?", isPresented: $confirm) {
                        Button("Create PIN") { perform(create: true) }
                    } message: {
                        Text("Record \(draft.id.uuidString.prefix(8)) · \(draft.name.isEmpty ? "Private" : draft.name). Share the PIN privately. It appears once.")
                    }
                Button("Check Status") { perform() }.disabled(last == nil)
                Button("Revoke PIN…") { confirmRevoke = true }
                    .disabled(last == nil)
                    .confirmationDialog("Revoke the selected PIN?", isPresented: $confirmRevoke) {
                        Button("Revoke PIN", role: .destructive) { perform(revoke: true) }
                    }
            }.disabled(working || !ready || dirty)
            deliveries
        } header: {
            Label("WsprryPi invitations", systemImage: "ticket")
        } footer: {
            Text("Check both files before requesting a replacement. Revocation cannot cancel links already issued.")
        }
        .onAppear {
            visible = true
            restore()
        }
        .onDisappear { visible = false }
    }

    private func perform(create: Bool = false, revoke: Bool = false) {
        guard !working, let id = create ? UUID() : last else { return }
        let previous = book
        let prior = draft
        if create {
            var item = draft
            item.invitations.append(id)
            guard persist(item) else { return }
        }
        working = true
        Task { @MainActor in
            defer { working = false }
            do {
                if create {
                    let pin = try await reader.issueInvitation(id)
                    message = "PIN issued. If you missed it, revoke it before requesting another."
                    guard visible, NSApp.isActive else { return }
                    let alert = NSAlert()
                    alert.messageText = "WsprryPi invitation"
                    alert.informativeText = "Share this PIN privately. It expires in 24 hours or on first redemption. Check Status for the expiry time."
                    let field = NSTextField(labelWithString: pin)
                    field.font = .monospacedDigitSystemFont(ofSize: 26, weight: .medium)
                    field.sizeToFit()
                    alert.accessoryView = field
                    alert.addButton(withTitle: "Done")
                    alert.runModal()
                    field.stringValue = ""
                } else {
                    message = try await reader.invitationState(id, revoke: revoke)
                }
            } catch SyncError.busy {
                if create {
                    do {
                        try store.save(previous, replacing: book)
                        book = previous
                        select(prior)
                    } catch {
                        message = "Creation declined. Refresh local records before retrying."
                        return
                    }
                }
                message = "PIN unavailable. Check active invitations before creating another."
            } catch {
                message = "Could not confirm the request. Check access and status before retrying."
            }
        }
    }
}

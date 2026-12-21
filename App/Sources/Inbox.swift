import SwiftUI
import IntakeCore
import DropboxIntegration

private extension Folder {
    var symbol: String {
        switch self {
        case .all: "tray.2"
        case .pi: "antenna.radiowaves.left.and.right"
        case .qr: "waveform"
        case .review: "eye"
        case .pending: "clock"
        case .quarantine: "exclamationmark.shield"
        case .resolved: "checkmark.circle"
        }
    }
}

struct InboxView: View {
    @Bindable var inbox: Inbox
    let settings: () -> Void
    @State private var order = [KeyPathComparator(\Submission.received, order: .reverse)]
    @FocusState private var searching: Bool

    var body: some View {
        HSplitView {
            List(selection: Binding<Folder?>(get: { inbox.folder }, set: { value in
                if let value { inbox.folder = value }
            })) {
                Section("Projects") { filters([.all, .pi, .qr]) }
                Section("Status") { filters([.review, .pending, .quarantine, .resolved]) }
            }
            .listStyle(.sidebar)
            .frame(minWidth: 175, idealWidth: 205, maxWidth: 240)
            .safeAreaInset(edge: .bottom) {
                Label("Sample data", systemImage: "testtube.2").padding()
            }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Text(inbox.folder.rawValue).font(.headline).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button(action: inbox.check) {
                        Label("Check Samples Now", systemImage: "arrow.clockwise")
                    }.labelStyle(.iconOnly).disabled(inbox.busy).help("Check Samples Now (⌘R)")
                    TextField("Search samples", text: $inbox.query).textFieldStyle(.roundedBorder)
                        .frame(width: 170).focused($searching).accessibilityLabel("Search samples")
                    if !inbox.query.isEmpty {
                        Button { inbox.query = ""; searching = true } label: {
                            Label("Clear Search", systemImage: "xmark.circle")
                        }.labelStyle(.iconOnly).help("Clear Search")
                    }
                    Button(action: settings) { Label("Settings", systemImage: "gearshape") }
                        .labelStyle(.iconOnly).help("Settings (⌘,)")
                }.padding(12)
                Divider()
                if inbox.visible.isEmpty {
                    ContentUnavailableView {
                        Label("No matching samples", systemImage: "magnifyingglass")
                    } description: {
                        Text("Try a different case, project, or status.").foregroundStyle(Color(nsColor: .labelColor))
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    content
                }
                Divider()
                HStack {
                    if inbox.busy { ProgressView().controlSize(.small) }
                    Text(inbox.status)
                    if let date = inbox.lastCheck {
                        Text(date, style: .time).monospacedDigit().accessibilityLabel("Last sample check \(date.formatted())")
                    }
                    Spacer()
                    Text("Samples: \(inbox.visible.count)  ·  Simulation only")
                }.font(.subheadline).padding(.horizontal, 14).frame(height: 33)
            }
            .frame(minWidth: 610, maxHeight: .infinity)
        }.frame(minWidth: 820, minHeight: 570)
    }

    private func filters(_ folders: [Folder]) -> some View {
        ForEach(folders) { folder in
            Label(folder.rawValue, systemImage: folder.symbol)
                .badge(inbox.contents(folder).count)
                .tag(folder)
        }
    }

    private var content: some View {
        VSplitView {
            Table(inbox.visible.sorted(using: order), selection: $inbox.selection, sortOrder: $order) {
                TableColumn("Project", value: \.project)
                TableColumn("Case", value: \.id)
                TableColumn("Received", value: \.received) { item in
                    Text(item.received.formatted(date: .numeric, time: .shortened)).monospacedDigit()
                }.width(min: 150)
                TableColumn("Status", value: \.status) { item in
                    Label(item.status, systemImage: item.outcome.folder.symbol)
                }.width(min: 165)
            }.frame(minHeight: 140, idealHeight: 250)
            detail.frame(minHeight: 285, idealHeight: 320)
        }
    }

    @ViewBuilder private var detail: some View {
        if let item = inbox.selected {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(item.project)  /  \(item.id)").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Label(item.status, systemImage: item.outcome.folder.symbol)
                        .font(.headline)
                        .foregroundStyle(statusColor(item.outcome))
                    Text("All diagnostic content remains untrusted.").font(.callout)
                    Text(item.outcome.explanation).fixedSize(horizontal: false, vertical: true)
                    Divider()
                    Grid(alignment: .leading, horizontalSpacing: 32, verticalSpacing: 8) {
                        ForEach(Array(zip(["Receipt", "Ciphertext SHA-256", "Dropbox content hash",
                                           "Decryption", "Archive structure"], item.outcome.results)), id: \.0) { name, result in
                            GridRow {
                                Text(name)
                                Label {
                                    Text(result)
                                } icon: {
                                    resultIcon(result)
                                }
                            }.accessibilityElement(children: .combine)
                        }
                    }
                }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }.id(item.id)
        } else {
            ContentUnavailableView("Select a sample", systemImage: "tray")
        }
    }

    private func statusColor(_ outcome: Outcome) -> Color {
        switch outcome {
        case .ready: .blue
        case .partial, .legacy, .waiting: .primary
        case .mismatch: .red
        case .resolved: .primary
        }
    }

    private func resultIcon(_ result: String) -> some View {
        let mark: (symbol: String, color: Color) = switch result {
        case "Valid", "Matched", "Successful", "Passed": ("checkmark.circle.fill", .green)
        case "Mismatch": ("xmark.circle.fill", .red)
        case "Blocked": ("exclamationmark.triangle.fill", .orange)
        case "Pending": ("clock.fill", .blue)
        case "Unavailable", "Unencrypted": ("minus.circle", .secondary)
        default: ("questionmark.circle", .secondary)
        }
        return Image(systemName: mark.symbol).foregroundStyle(mark.color)
    }
}


extension DirectCandidate {
    var inboxTitle: String { issue.map { "Issue #" + $0 } ?? "PIN submission" }
    var reference: String { String(id.uuidString.prefix(8)) }
}

struct LiveActivity: View {
    let status: DropboxStatus

    var body: some View {
        Form {
            Text(status.summary)
            if !status.candidates.isEmpty { Text(status.betaMessage) }
            Text(status.lastCheckLabel)
            Text(status.monitorLabel)
        }.formStyle(.grouped)
    }
}

struct SubmissionLink: Identifiable {
    let title: String
    let id: URL

    static func destinations(issue: String?, invitation: Concern?) -> [Self] {
        var links = [Self]()
        if let number = issue ?? invitation?.issue,
           number.wholeMatch(of: /[1-9][0-9]{0,9}/) != nil,
           let url = URL(string: "https://github.com/WsprryPi/WsprryPi/issues/" + number) {
            links.append(Self(title: "Open Issue #" + number, id: url))
        }
        // Accept one mailbox only. Encode the local part so it cannot inject mail headers.
        if issue == nil, let address = invitation?.inboxEmail.trimmingCharacters(in: .whitespacesAndNewlines),
           let match = address.wholeMatch(of: /([A-Za-z0-9_+.'-]+)@([A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*)/),
           let local = String(match.1).addingPercentEncoding(withAllowedCharacters: .alphanumerics),
           let url = URL(string: "mailto:" + local + "@" + match.2) {
            links.append(Self(title: "Email " + address, id: url))
        }
        return links
    }
}

struct InboxRow: Identifiable {
    let candidate: DirectCandidate
    var id: UUID { candidate.id }
    var reference: String { candidate.reference }
    let inboxTitle, person, email: String
    let links: [SubmissionLink]

    init(_ item: DirectCandidate, details: [String: Concern]) {
        candidate = item
        let record = item.invitationStem == nil ? nil : details[item.stem]
        links = SubmissionLink.destinations(issue: item.issue, invitation: record)
        let issue = record?.issue ?? ""
        inboxTitle = item.inboxTitle + (issue.isEmpty ? "" : " · #" + issue)
        person = [record?.name, record?.callsign].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        email = record?.inboxEmail ?? ""
    }
}

struct LiveInbox: View {
    @State private var maintaining = false
    let status: DropboxStatus
    let importFile: () -> Void
    let settings: () -> Void
    @State private var query = ""
    @State private var selection: UUID?
    @State private var order = [KeyPathComparator(\InboxRow.inboxTitle)]

    private var rows: [InboxRow] {
        status.candidates.map { InboxRow($0, details: status.pinDetails) }.filter {
            $0.person.localizedCaseInsensitiveContains(query) || $0.email.localizedCaseInsensitiveContains(query) ||
            query.isEmpty || $0.inboxTitle.localizedCaseInsensitiveContains(query)
                || $0.reference.localizedCaseInsensitiveContains(query)
        }.sorted(using: order)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("WsprryPi").font(.headline)
                Spacer()
                TextField("Search submissions", text: $query).textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 210).accessibilityLabel("Search submissions")
                Button("Import Submission…", systemImage: "square.and.arrow.down", action: importFile)
                    .labelStyle(.iconOnly).help("Import Submission… (⌘O)")
                Button("Check Now", systemImage: "arrow.clockwise") { status.checkBeta() }
                    .disabled(!status.canCheck).help("Check Now (⌘R)")
                Button("Settings", systemImage: "gearshape", action: settings)
                    .labelStyle(.iconOnly).help("Settings (⌘,)")
            }.padding(14)
            Divider()
            if status.candidates.isEmpty {
                ContentUnavailableView {
                    Label(status.summary, systemImage: status.icon)
                } description: {
                    if !status.configured {
                        Text("Configure the Dropbox reader and Incoming folder on this Mac.")
                    } else if status.failed || status.unavailable {
                        Text("Review the WsprryPi reader in Settings → Accounts.")
                    }
                } actions: {
                    if !status.configured || status.failed || status.unavailable {
                        Button("Open Settings", action: settings)
                    }
                }
            } else {
                Table(rows, selection: $selection, sortOrder: $order) {
                    TableColumn("Submission", value: \.inboxTitle)
                        .width(min: 136, ideal: 155)
                    TableColumn("Name / Callsign", value: \.person) { row in
                        Text(verbatim: row.person).lineLimit(1).help(row.person)
                    }.width(min: 110, ideal: 190)
                    TableColumn("Email", value: \.email) { row in
                        Text(verbatim: row.email).lineLimit(1).truncationMode(.middle).help(row.email)
                    }.width(min: 120, ideal: 220)
                    TableColumn("Reference", value: \.reference) { item in
                        Text(item.reference).monospaced()
                    }.width(90)
                }
                .overlay {
                    if rows.isEmpty { ContentUnavailableView.search(text: query) }
                }
                .contextMenu(forSelectionType: UUID.self) { ids in
                    if let item = rows.first(where: { ids.contains($0.id) }) {
                        Button("Inspect Submission…") { status.review(item.candidate) }.disabled(status.reviewBusy())
                        if !item.links.isEmpty {
                            Divider()
                            ForEach(item.links) { link in
                                Link(destination: link.id) { Text(verbatim: link.title) }
                            }
                        }
                    }
                } primaryAction: { ids in
                    if let item = rows.first(where: { ids.contains($0.id) }) { status.review(item.candidate) }
                }
                HStack {
                    Text(status.reviewBusy() ? "Inspection in progress…" : status.betaMessage)
                    Spacer()
                    Button("Inspect Submission…") {
                        if let item = rows.first(where: { $0.id == selection }) { status.review(item.candidate) }
                    }
                    .keyboardShortcut(.return, modifiers: [.command])
                    .disabled(status.reviewBusy() || !rows.contains(where: { $0.id == selection }))
                }.padding(12)
            }
            Divider()
            HStack {
                if status.working { ProgressView().controlSize(.small) }
                if !status.candidates.isEmpty { Text("\(rows.count) of \(status.candidates.count)") }
                Button(status.maintenanceAttention > 0 ? "Maintenance (\(status.maintenanceAttention))…" : "Maintenance…") { maintaining = true }
                    .disabled(status.reader == nil || status.demo)
                    .sheet(isPresented: $maintaining) {
                        if let reader = status.reader { MaintenanceView(status: status, reader: reader) }
                    }
                Text(status.monitorLabel)
                Spacer()
                Text(status.lastCheckLabel)
            }.font(.callout).padding(12)
        }
        .frame(minWidth: 570, minHeight: 330)
        .onChange(of: query) { selection = nil }
        .onChange(of: status.candidates.map(\.id)) {
            if !status.working && !rows.contains(where: { $0.id == selection }) { selection = nil }
        }
    }
}

struct MaintenanceView: View {
    let status: DropboxStatus
    let reader: BetaReader?
    init(status: DropboxStatus, reader: BetaReader?) {
        self.status = status
        self.reader = reader
        #if DEBUG
            if reader == nil {
                let sample = MaintenanceReport.fixture()
                _report = State(initialValue: sample)
                _selection = State(initialValue: sample.rows.first?.id)
            }
        #endif
    }
    @Environment(\.dismiss) var dismiss
    @State private var report: MaintenanceReport?
    @State private var selection: UUID?
    @State private var error = ""
    @State private var saving = false

    func refresh() async {
        guard status.validateBinding() else {
            dismiss()
            return
        }
        guard let reader else { return }
        do {
            let next = try await reader.maintenance()
            guard status.validateBinding() else {
                dismiss()
                return
            }
            report = next
            status.updateNotice(next)
        } catch {
            report = nil
            self.error = "Local history unavailable. Check storage and reopen."
        }
    }

    func apply(_ action: ReviewAction, _ row: ReviewRow) {
        guard !saving, let reader, let report, status.validateBinding() else { return }
        saving = true
        error = ""
        Task {
            defer { saving = false }
            do { try await reader.decide(row.candidate, action, report: report) } catch {
                self.error = "Change blocked. Check the latest listing, local storage, and PIN validation."
            }
            await refresh()
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("WsprryPi maintenance").font(.title2.bold()).accessibilityLabel("WsprryPi maintenance")
            Text("Remote removal unavailable · 0 bytes proposed locally or remotely.")
            if let report {
                Text(report.summary).font(.callout).foregroundStyle(.secondary)
                List(report.rows, selection: $selection) { row in
                    VStack(alignment: .leading) {
                        Text(row.reference + " · " + row.decision.rawValue + (row.held ? " · held" : ""))
                        Text(row.review(at: report.now, days: report.days)).foregroundStyle(.secondary)
                    }.tag(row.id)
                }.frame(height: 96).accessibilityLabel("Submission history")
                if let row = report.rows.first(where: { $0.id == selection }) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 9) {
                            Text(row.reference + " · " + (row.archived ? "Archive recorded" : "Keep locally")).font(
                                .headline)
                            Text("Direct upload · Inspection " + row.check.rawValue)
                            Text("Untrusted diagnostic content. Decisions never grant access to files.").font(.callout)
                            ForEach(row.details, id: \.self) { Text($0).monospacedDigit() }
                            Text(row.reason)
                            if row.complete {
                                Text("Potential remote savings if eligible: " + String(row.potentialBytes) + " bytes · Local savings: 0 bytes")
                            }
                            Text(
                                "Hold blocks decisions. Keep or reopen clears resolution. Resolve starts a reminder. Reject flags this pair for review."
                            )
                            HStack {
                                Button(row.held ? "Release Hold" : "Hold") { apply(row.held ? .release : .hold, row) }
                                ControlGroup {
                                    Button("Keep") { apply(.keep, row) }
                                    Button("Resolve") { apply(.resolve, row) }.disabled(row.decision == .resolved)
                                    Button("Reject") { apply(.reject, row) }
                                    Button("Reopen") { apply(.reopen, row) }
                                }.disabled(row.held || !row.complete)
                            }
                            Stepper(
                                "Review all resolved cases after \(report.days) days",
                                value: Binding(get: { report.days }, set: { apply(.interval($0), row) }), in: 30...90)
                            if row.archived {
                                Button("Inspect Local Archive…") {
                                    guard let reader, status.validateBinding() else { return }
                                    dismiss()
                                    status.openReview?(reader, row.candidate, true)
                                }.disabled(status.reviewBusy() || row.check == .quarantine)
                            } else if row.complete && row.current {
                                Button("Archive Both Downloads") { apply(.archive, row) }
                                    .disabled(row.check == .quarantine || row.needsRedemption ||
                                        !status.candidates.contains(where: { $0.id == row.id }))
                                if !status.candidates.contains(where: { $0.id == row.id }) {
                                    Text("Check the inbox to confirm both downloads before archiving.")
                                }
                                Text(
                                    "Reuses both files. Private submissions require a validated PIN redemption from inspection."
                                ).font(.callout)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(minHeight: 190)
                } else {
                    Text("Select one observation to review its files and protection.").frame(minHeight: 190)
                }
            }
            if !error.isEmpty { Text(error) }
            HStack {
                Button("Refresh") {
                    error = ""
                    Task { await refresh() }
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }.disabled(saving).padding(18).frame(width: 510, height: 540)
            .task { await refresh() }
            .onChange(of: status.lastCheck) { Task { await refresh() } }
    }
}

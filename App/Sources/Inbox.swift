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

struct ReviewDestination: Identifiable {
    let id = UUID()
    var target: UUID?
    var token: SubmissionLinkToken?
}

private struct LocalTarget: Equatable {
    let id: UUID?
    let folder: SyncFolder?
    let scan: UUID
    let scanning: Bool
}

private struct LocalActions: ViewModifier {
    let status: DropboxStatus
    let selection: UUID?
    @Binding var pair: FinderSelection?
    @Binding var pending: FinderSelection?
    @Binding var message: String
    @Binding var deletable: Bool

    func body(content: Content) -> some View {
        let target = LocalTarget(id: selection, folder: status.folder, scan: status.scanID, scanning: status.working)
        content
            .task(id: target) {
                pair = nil
                deletable = false
                pending = nil
                guard !target.scanning, let id = target.id, let reader = status.reader, let folder = target.folder,
                      !status.demo, status.validateBinding() else { return }
                var probe = LocalFileProbe()
                while !Task.isCancelled {
                    if pair?.available(in: folder, for: id) != true {
                        pair = nil
                        if let report = try? await reader.maintenance(),
                           probe.needsCheck(id, report: report, folder: folder),
                           let next = try? await reader.actions().localSelection(id, report: report, folder: folder),
                           !Task.isCancelled {
                            pair = next
                        }
                    }
                    let writable = pair?.canTrash == true
                    if writable != deletable { deletable = writable }
                    do { try await Task.sleep(for: .seconds(2)) } catch { return }
                }
            }
            .alert("Move both originals to Trash?", isPresented: Binding(
                get: { pending != nil }, set: { if !$0 { pending = nil } }
            ), presenting: pending) { approved in
                Button("Move to Trash", role: .destructive) {
                    guard !status.working, target.scan == status.scanID, approved == pair, approved.available(in: status.folder, for: selection),
                          status.validateBinding(), !status.demo else {
                        message = ActionBlock.unavailable.message
                        return
                    }
                    defer { pair = nil }
                    do {
                        try approved.moveToTrash()
                        message = "Moved both files to Trash."
                        if !status.monitoring { status.checkBeta() }
                    } catch { message = (error as? ActionBlock)?.message ?? ActionBlock.localFiles.message }
                }
                Button("Cancel", role: .cancel) {}
            } message: { approved in
                Text(approved.names.joined(separator: "\n") + "\nThis deletion can sync to other devices. Existing archives stay on this Mac.")
            }
    }
}

struct LiveInbox: View {
    @Bindable var status: DropboxStatus
    let importFile: () -> Void
    let settings: () -> Void
    @State private var query = ""
    @State private var pair: FinderSelection?
    @State private var pending: FinderSelection?
    @State private var deletable = false
    @State private var selection: UUID?
    @State private var order = [KeyPathComparator(\InboxRow.inboxTitle)]

    @ViewBuilder private func commands(_ id: UUID) -> some View {
        Button("Review in Maintenance…") { review(id) }
        Button("Copy Link") { perform(id, reveal: false) }.keyboardShortcut("c", modifiers: [.command,.shift])
        Button("Show in Finder") { perform(id, reveal: true) }.keyboardShortcut("r", modifiers: [.command,.shift])
            .disabled(status.working || pair?.available(in: status.folder, for: id) != true)
        Button("Delete…") { pending = pair }
            .disabled(status.working || pair?.available(in: status.folder, for: id) != true || !deletable)
    }

    private func review(_ id: UUID) {
        guard id == selection, status.candidates.contains(where: { $0.id == id }), !status.demo,
              status.validateBinding(), status.reader != nil, status.destination == nil else { return }
        status.destination = ReviewDestination(target: id)
    }

    private func perform(_ id: UUID, reveal: Bool) {
        guard let reader = status.reader, !status.demo, status.validateBinding() else { return }
        let scan = status.scanID
        Task {
            do {
                let report = try await reader.maintenance()
                status.actionMessage = await status.perform(id, report, reader: reader, reveal: reveal) {
                    selection == id && status.scanID == scan && status.destination == nil &&
                    rows.contains(where: { $0.id == id })
                }
            } catch { status.actionMessage = ActionBlock.unavailable.message }
        }
    }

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
                        Text("Choose the folder where WsprryPi submissions arrive in Settings → Projects.")
                    } else if status.failed || status.unavailable {
                        Text("Check the WsprryPi folder in Settings → Projects.")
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
                        if ids.count == 1, selection == item.id {
                            commands(item.id)
                            Divider()
                        }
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
                    Text(status.reviewBusy() ? "Inspection in progress…" : status.betaMessage).lineLimit(2)
                    if let selection, rows.contains(where: { $0.id == selection }) {
                        Menu("Actions") { commands(selection) }.fixedSize().accessibilityLabel("Submission actions")
                    }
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
                Button(status.maintenanceAttention > 0 ? "Maintenance (\(status.maintenanceAttention))…" : "Maintenance…") { status.destination = ReviewDestination() }
                    .disabled(status.reader == nil || status.demo)

                if status.actionMessage.isEmpty {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            Text(status.monitorLabel).fixedSize()
                            Spacer()
                            Text(status.lastCheckLabel).fixedSize()
                        }
                        HStack {
                            Text(status.working ? "Checking…" : status.monitoring ? "Monitoring" : status.canCheck ? "Paused" : "Monitoring off")
                                .help(status.monitorLabel)
                            Spacer()
                            Text(status.lastCheck.map { "Last check " + $0.formatted(date: .omitted, time: .shortened) } ?? "No checks yet")
                                .help(status.lastCheckLabel)
                        }
                    }
                } else {
                    Text(status.actionMessage)
                        .help(status.actionMessage)
                        .onChange(of: status.actionMessage, initial: true) {
                            if !status.actionMessage.isEmpty {
                                AccessibilityNotification.Announcement(status.actionMessage).post()
                            }
                        }
                    Spacer()
                }
            }.font(.callout).lineLimit(1).padding(12)
        }
        .modifier(LocalActions(status: status, selection: selection, pair: $pair, pending: $pending, message: $status.actionMessage, deletable: $deletable))
        .sheet(item: $status.destination) { request in
            if let reader = status.reader { MaintenanceView(status: status, reader: reader, request: request) }
        }
        .frame(minWidth: 570, minHeight: 330)
        .onChange(of: query) { selection = nil; status.actionMessage = "" }
        .onChange(of: status.candidates.map(\.id)) {
            if !status.working && !rows.contains(where: { $0.id == selection }) { selection = nil }
        }
    }
}

struct MaintenanceView: View {
    let status: DropboxStatus
    let reader: BetaReader?
    let request: ReviewDestination
    init(status: DropboxStatus, reader: BetaReader?, request: ReviewDestination = ReviewDestination()) {
        self.request = request
        _selection = State(initialValue: request.target)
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
    @State private var pair: FinderSelection?
    @State private var pending: FinderSelection?
    @State private var deletable = false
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
            if report == nil, let token = request.token, (try? next.resolve(token)) != request.target {
                selection = nil
                self.error = ActionBlock.unavailable.message
                return
            }
            report = next
            status.updateNotice(next)
        } catch {
            report = nil
            self.error = "Local history unavailable. Check storage and reopen."
        }
    }

    private func perform(_ id: UUID, _ report: MaintenanceReport, reveal: Bool) {
        guard let reader, !saving else { return }
        let scan = status.scanID
        Task {
            error = await status.perform(id, report, reader: reader, reveal: reveal) {
                selection == id && scan == status.scanID && status.destination?.id == request.id
            }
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
            Text("Finder and Delete use the original files in your project folder.")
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
                            Text(row.reference + " · " + (row.archived ? "Archive recorded" : "No pinned archive")).font(
                                .headline)
                            Text("Direct upload · Inspection " + row.check.rawValue)
                            Text("Untrusted diagnostic content. Decisions never grant access to files.").font(.callout)
                            if row.complete {
                                HStack {
                                    Button("Copy Link") { perform(row.id, report, reveal: false) }
                                        .keyboardShortcut("c", modifiers: [.command,.shift])
                                        .help("Copy a local reference for this Mac. Clipboard sync may carry it elsewhere.")
                                    Button("Show in Finder") { perform(row.id, report, reveal: true) }
                                        .keyboardShortcut("r", modifiers: [.command,.shift])
                                        .disabled(status.working || pair?.available(in: status.folder, for: row.id) != true)
                                    Button("Delete…") { pending = pair }
                                        .disabled(status.working || pair?.available(in: status.folder, for: row.id) != true || !deletable)
                                }
                            }
                            ForEach(row.details, id: \.self) { Text($0).monospacedDigit() }
                            Text(row.reason)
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
                                Button("Archive Both Files") { apply(.archive, row) }
                                    .disabled(row.check == .quarantine || row.needsRedemption ||
                                        !status.candidates.contains(where: { $0.id == row.id }))
                                if !status.candidates.contains(where: { $0.id == row.id }) {
                                    Text("Check the inbox for both local files before archiving.")
                                }
                                Text(
                                    "Saves a private copy of both files. Private submissions require a validated PIN redemption from inspection."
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
        }.interactiveDismissDisabled(saving).disabled(saving).padding(18).frame(width: 510, height: 540)
            .modifier(LocalActions(status: status, selection: selection, pair: $pair, pending: $pending, message: $error, deletable: $deletable))
            .task { await refresh() }
            .onChange(of: selection) { error = "" }
            .onChange(of: status.lastCheck) { Task { await refresh() } }
    }
}

extension DropboxStatus {
    func perform(_ id: UUID, _ report: MaintenanceReport, reader: BetaReader, reveal: Bool,
                 valid: () -> Bool) async -> String {
        let choice = folder
        func current() -> Bool {
            !demo && validateBinding() && self.reader?.namespace == reader.namespace && valid() &&
                (!reveal || (choice == folder))
        }
        guard current() else { return ActionBlock.unavailable.message }
        do {
            let action = reader.actions()
            if reveal {
                guard choice != nil else { return "Choose a folder in Projects first." }
                try await action.reveal(id, report: report, folder: choice, valid: current) {
                    NSWorkspace.shared.activateFileViewerSelecting($0)
                }
                return "Sent both files to Finder."
            }
            try await action.copy(id, report: report, valid: current) {
                let board = NSPasteboard.general
                board.clearContents()
                return board.setString($0, forType: .string)
            }
            return "Submission link copied."
        } catch { return (error as? ActionBlock)?.message ?? ActionBlock.unavailable.message }
    }
}

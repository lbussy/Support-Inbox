import IntakePersistence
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
    private let invitation: Concern?
    var links: [SubmissionLink] { SubmissionLink.destinations(issue: candidate.issue, invitation: invitation) }

    init(_ item: DirectCandidate, details: [String: Concern]) {
        candidate = item
        let record = item.invitationStem == nil ? nil : details[item.stem]
        invitation = record
        let issue = record?.issue ?? ""
        inboxTitle = item.inboxTitle + (issue.isEmpty ? "" : " · #" + issue)
        person = [record?.name, record?.callsign].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        email = record?.inboxEmail ?? ""
    }
}

private struct LocalTarget: Equatable {
    let id: UUID?
    let folder: SyncFolder?
    let scan: UUID
    let scanning: Bool
}

private struct Deletion {
    let id: UUID
    let archived: Bool
    let originals: FinderSelection?
    let stem: String
    let scan: UUID
}

private struct LocalActions: ViewModifier {
    let status: DropboxStatus
    let selection: UUID?
    @Binding var pair: FinderSelection?
    @Binding var pending: Deletion?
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
            .alert(pending?.archived == true ? "Delete archived submission?" : "Move both originals to Trash?", isPresented: Binding(
                get: { pending != nil }, set: { if !$0 { pending = nil } }
            ), presenting: pending) { approved in
                Button("Move to Trash", role: .destructive) {
                    guard !status.working, approved.scan == status.scanID, approved.id == selection,
                          approved.archived == status.showingArchive, approved.originals == pair,
                          status.validateBinding(), !status.demo else {
                        message = ActionBlock.unavailable.message
                        return
                    }
                    defer { pair = nil }
                    if approved.archived {
                        status.deleteArchive(approved.id, originals: approved.originals)
                        return
                    }
                    guard let originals = approved.originals, originals.available(in: status.folder, for: selection)
                    else { message = ActionBlock.unavailable.message; return }
                    do {
                        try originals.moveToTrash()
                        message = "Moved both files to Trash."
                        if !status.monitoring { status.checkBeta() }
                    } catch { message = (error as? ActionBlock)?.message ?? ActionBlock.localFiles.message }
                }
                Button("Cancel", role: .cancel) {}
            } message: { approved in
                if let originals = approved.originals {
                    Text(originals.names.joined(separator: "\n") + (approved.archived
                        ? "\nBoth originals and the private copy will move to Trash. Deleting originals can sync to other devices."
                        : "\nThis deletion can sync to other devices. Existing archives stay on this Mac."))
                } else {
                    Text(approved.stem + "\nOnly the private copy will move to Trash. No matching originals were found.")
                }
            }
    }
}

struct QueueRow: Identifiable {
    let id, project, title, status, explanation: String
    let received: Date
    let folder: Folder
    let checks: [(String, String)]
    let live: InboxRow?
    private(set) var standard: StandardCase?

    init(_ item: StandardCase, label: String) {
        standard = item
        live = nil
        id = "standard/\(item.project)/\(item.id)"
        project = label
        title = "Case #\(item.id)"
        received = item.created
        switch item.outcome {
        case "inspected":
            folder = .review
            status = "Ready for review"
            explanation = "The stored archive matched its inventory during the last inspection."
            checks = [("Inventory", "Matched")]
        case "pending":
            folder = .pending
            status = "Awaiting inspection"
            explanation = "The original is stored. Open the case to inspect it."
            checks = [("Inspection", "Pending")]
        default:
            folder = .quarantine
            status = "Quarantined"
            explanation = "Inspection is blocked. The original evidence is preserved."
            checks = [("Inspection", "Blocked")]
        }
    }
    var person: String { live?.person ?? "" }
    var email: String { live?.email ?? "" }
    var reference: String { live?.reference ?? standard?.uuid ?? "" }

    init(_ sample: Submission) {
        id = sample.id
        title = sample.id
        project = sample.project
        received = sample.received
        status = sample.status
        explanation = sample.explanation
        folder = sample.folder
        checks = Array(zip(["Receipt", "Ciphertext SHA-256", "Dropbox content hash",
                            "Decryption", "Archive structure"], sample.outcome.results))
        live = nil
    }

    init(_ row: InboxRow, record: InboxRecord?) {
        live = row
        id = row.id.uuidString
        title = row.inboxTitle
        project = "WsprryPi"
        received = record.map { Date(timeIntervalSince1970: Double($0.first)) } ?? .distantPast
        switch record?.check {
        case .quarantine:
            folder = .quarantine
            status = "Quarantined"
            explanation = "Inspection was blocked. No successful validation is recorded."
            checks = [("Inspection", "Blocked")]
        case .passed:
            folder = record?.decision == .resolved ? .resolved : .review
            status = folder == .resolved ? "Resolved" : "Ready for review"
            explanation = "The last approved inspection passed for this exact submission."
            checks = [("Receipt hashes", "Matched"), ("Decryption", "Successful"), ("Archive structure", "Passed")]
        case .unchecked, nil:
            folder = .pending
            status = "Awaiting inspection"
            explanation = "Choose Inspect Submission to review the files and approve decryption."
            checks = [("Inspection", "Pending")]
        }
    }

    func matches(_ filter: Folder) -> Bool {
        filter == .all || (standard == nil && project == filter.rawValue) || folder == filter
    }
}

@MainActor @Observable
final class InboxControls {
    var projectID: String?
    var filter: Folder = .all
    var contacts = false
    var query = ""
}

struct InboxView: View {
    private struct HistoryRoute: Identifiable {
        let id = UUID()
        let project: String?
        let caseID: Int64?
    }

    @State private var historyRoute: HistoryRoute?
    @State private var caseSelection: String?

    private func openCase(_ item: StandardCase) {
        historyRoute = HistoryRoute(project: item.project, caseID: item.id)
    }
    private var controls: InboxControls { status.inboxControls }
    private var contacts: Bool { inbox == nil && controls.projectID == nil && controls.contacts }
    private var externalID: String? {
        guard inbox == nil, !archived else { return nil }
        return controls.projectID ?? selected?.standard?.project
    }
    private var externalOnly: Bool {
        inbox == nil && !archived && folder == .all && items.isEmpty && !status.projectSnapshot.isEmpty
    }
    @FocusState private var searching: Bool
    private var folder: Folder { inbox?.folder ?? controls.filter }
    private var search: Binding<String> {
        Binding(get: { inbox?.query ?? controls.query }, set: { value in
            if let inbox { inbox.query = value } else { controls.query = value }
        })
    }
    private var selectedKey: Binding<String?> {
        Binding(get: {
            if let inbox { return inbox.selection }
            return caseSelection ?? selection?.uuidString
        }, set: { value in
            if let inbox {
                inbox.selection = value
            } else {
                selection = value.flatMap(UUID.init(uuidString:))
                caseSelection = value?.hasPrefix("standard/") == true ? value : nil
            }
        })
    }
    private var selected: QueueRow? {
        guard let key = selectedKey.wrappedValue else { return nil }
        return rows.first { $0.id == key }
    }
    private var queue: [QueueRow] {
        if let inbox { return inbox.contents(.all, archived: archived).map(QueueRow.init) }
        let local: [QueueRow] = archived ? [] : status.projectSnapshot.flatMap { project in
            (status.standardInbox[project.id] ?? []).map { QueueRow($0, label: project.label) }
        }
        return local + items.map { item in
            let details = archived ? status.archivedDetails[item.id].map { [item.stem: $0] } ?? [:] : status.pinDetails
            return QueueRow(InboxRow(item, details: details), record: status.records[item.id])
        }
    }
    private var rows: [QueueRow] {
        if let inbox { return inbox.visible.map(QueueRow.init).sorted(using: order) }
        let term = controls.query.trimmingCharacters(in: .whitespacesAndNewlines)
        return queue.filter { row in
            row.matches(folder) && (controls.projectID == nil || row.standard?.project == controls.projectID)
                && (term.isEmpty ||
                [row.project, row.standard?.project ?? "", row.title, row.status, row.reference, row.person, row.email]
                    .joined(separator: " ").localizedCaseInsensitiveContains(term))
        }.sorted(using: order)
    }

    @Bindable var status: DropboxStatus
    let inbox: Inbox?
    let importFile: () -> Void
    let settings: () -> Void
    @State private var pair: FinderSelection?
    @State private var pending: Deletion?
    @State private var deletable = false
    @State private var selection: UUID?
    private var archived: Bool { inbox?.showingArchive ?? status.showingArchive }
    private var mailbox: Binding<Bool> {
        Binding(get: { archived }, set: { value in
            if let inbox { inbox.showingArchive = value } else { status.showingArchive = value }
        })
    }
    private var items: [DirectCandidate] { archived ? status.archives : status.candidates }
    @State private var order = [KeyPathComparator(\QueueRow.received, order: .reverse)]

    @ViewBuilder private func commands(_ id: UUID) -> some View {
        let available = !status.working && pair?.available(in: status.folder, for: id) == true
        Button("Copy Link") { perform(id, reveal: false) }.keyboardShortcut("c", modifiers: [.command,.shift])
            .disabled(!available)
            .help("Copy a file URL for the original encrypted submission.")
        Button("Show in Finder") { perform(id, reveal: true) }.keyboardShortcut("r", modifiers: [.command,.shift])
            .disabled(!available)
        if let record = status.records[id], record.check == .passed {
            Divider()
            let reopen = record.decision == .resolved
            Button(reopen ? "Reopen" : "Mark as Resolved") {
                status.setResolved(!reopen, for: id)
            }
            .disabled(!record.canChangeResolution || status.working || status.reviewBusy())
            .help(record.canChangeResolution ? "Change local review status only." : "Review status is locked for this submission.")
        }
        Divider()
        if archived {
            Button("Restore to Inbox") { status.restore(id) }
                .disabled(!available || !status.canRestore(id) || status.reviewBusy())
                .help("Return this submission to Inbox. Both originals must be available.")
        } else {
            Button("Archive") { status.archive(id) }
                .disabled(!available || status.reviewBusy())
                .help("Move to Archived and save a private copy. The originals stay in the folder.")
        }
        Divider()
        let savedOnly = archived && !status.canRestore(id)
        Button("Delete…") {
            guard let item = items.first(where: { $0.id == id }) else { return }
            pending = Deletion(id: id, archived: archived, originals: savedOnly ? nil : pair,
                               stem: item.stem, scan: status.scanID)
        }
        .disabled(status.working || (archived && (!status.canCheck || status.failed || status.reviewBusy()))
            || (!savedOnly && (!available || !deletable)))
        .help(archived ? "Move the private copy and matching originals to Trash." : "Move both originals to Trash.")
    }

    private func perform(_ id: UUID, reveal: Bool) {
        guard let reader = status.reader, !status.demo, status.validateBinding() else { return }
        let scan = status.scanID
        Task {
            do {
                let report = try await reader.maintenance()
                status.actionMessage = await status.perform(id, report, reader: reader, reveal: reveal) {
                    selection == id && status.scanID == scan &&
                    rows.contains(where: { $0.live?.id == id })
                }
            } catch { status.actionMessage = ActionBlock.unavailable.message }
        }
    }


    private func filters(_ folders: [Folder]) -> some View {
        let records = queue
        return ForEach(folders) { value in
            Label(value.rawValue, systemImage: value.symbol)
                .badge(records.filter { $0.matches(value) }.count).tag(value.rawValue)
        }
    }

    private var centeredImport: Bool {
        inbox == nil && (folder == .qr || (folder == .pi && !archived && items.isEmpty))
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            Picker("Mailbox", selection: mailbox) {
                Text("Inbox").tag(false)
                Text("Archived").tag(true)
            }.pickerStyle(.segmented).labelsHidden().padding(12)
            List(selection: Binding<String?>(get: {
                if inbox == nil, let id = controls.projectID { return "project/" + id }
                return folder.rawValue
            }, set: { key in
                guard let key else { return }
                if let inbox { inbox.folder = Folder(rawValue: key) ?? .all }
                else {
                    controls.projectID = key.hasPrefix("project/") ? String(key.dropFirst(8)) : nil
                    controls.filter = Folder(rawValue: key) ?? .all
                }
            })) {
                Section("Projects") {
                    filters([.all, .pi, .qr])
                    if inbox == nil && !archived {
                        ForEach(status.projectSnapshot, id: \.id) { project in
                            Label(project.label, systemImage: "folder")
                                .badge(status.standardInbox[project.id]?.count ?? 0)
                                .help(project.id).tag("project/" + project.id)
                        }
                    }
                }
                Section("Status") { filters([.review, .pending, .quarantine, .resolved]) }
            }.listStyle(.sidebar)
            if inbox != nil {
                Label("Sample data", systemImage: "testtube.2").padding()
            } else if let id = controls.projectID {
                Button("Project Cases…", systemImage: "folder") {
                    historyRoute = HistoryRoute(project: id, caseID: nil)
                }.padding(.vertical, 14)
            } else if !centeredImport {
                Button("Import Submission…", systemImage: "square.and.arrow.down", action: importFile)
                    .help("Import a QRSSMac ZIP or encrypted submission (⌘O)").padding(.vertical, 14)
            }
            if inbox == nil, let reviewer = status.standardReviewer {
                Menu("Project History", systemImage: "clock.arrow.circlepath") {
                    Button("All Local Projects…") {
                        historyRoute = HistoryRoute(project: nil, caseID: nil)
                    }
                    ForEach(status.projectSnapshot, id: \.id) { project in
                        Button("\(project.label) · \(project.id)…") {
                            historyRoute = HistoryRoute(project: project.id, caseID: nil)
                        }
                    }
                }.padding(12)
                .sheet(item: $historyRoute) { route in
                    VStack(alignment: .leading) {
                        HStack {
                            Text("Project history").font(.title2.bold())
                            Spacer()
                            Button("Done") { historyRoute = nil }.keyboardShortcut(.cancelAction)
                        }
                        Form {
                            LocalProjects(reviewer: reviewer, status: status, historyOnly: true,
                                          focusedProject: route.project, focusedCase: route.caseID)
                        }.formStyle(.grouped)
                    }.padding().frame(minWidth:620,minHeight:480)
                }
            }
        }.frame(minWidth: 185, idealWidth: 205, maxWidth: 240)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text(folder == .all ? (archived ? "Archived" : "Inbox") : folder.rawValue)
                .font(.headline).lineLimit(1).accessibilityAddTraits(.isHeader)
            Spacer()
            if let inbox {
                Button("Check Samples Now", systemImage: "arrow.clockwise", action: inbox.check)
                    .disabled(inbox.busy).help("Check Samples Now (⌘R)")
            } else {
                if folder != .qr && controls.projectID == nil {
                    columnButton
                }
                Button("Check Now", systemImage: "arrow.clockwise", action: status.checkInbox)
                    .disabled(!status.canCheckInbox).help("Check Now (⌘R)")
            }
            if inbox != nil || folder != .qr { searchField }
            Button("Settings", systemImage: "gearshape", action: settings).help("Settings (⌘,)")
        }.labelStyle(.iconOnly).padding(12)
    }

    private var columnButton: some View {
        Button(contacts ? "Show submission columns" : "Show contact columns",
               systemImage: contacts ? "list.bullet" : "person.text.rectangle") {
            controls.contacts.toggle()
        }.help(contacts ? "Show submission columns" : "Show name, callsign, email, and reference columns")
    }

    @ViewBuilder private var searchField: some View {
        TextField(inbox == nil ? "Search submissions" : "Search samples", text: search)
            .textFieldStyle(.roundedBorder).frame(width: 170).focused($searching)
        if !search.wrappedValue.isEmpty {
            Button("Clear Search", systemImage: "xmark.circle") { search.wrappedValue = ""; searching = true }
                .help("Clear Search")
        }
    }

    @ViewBuilder private var table: some View {
        if contacts {
            Table(rows, selection: selectedKey, sortOrder: $order) {
                TableColumn("Submission", value: \.title).width(min: 124, ideal: 130)
                TableColumn("Name / Callsign", value: \.person) { row in
                    Text(verbatim: row.person).lineLimit(1).help(row.person)
                }.width(min: 110, ideal: 125)
                TableColumn("Email", value: \.email) { row in
                    Text(verbatim: row.email).lineLimit(1).truncationMode(.middle).help(row.email)
                }.width(min: 120, ideal: 155)
                TableColumn("Reference", value: \.reference) { Text($0.reference).monospaced() }.width(90)
            }
        } else {
            Table(rows, selection: selectedKey, sortOrder: $order) {
                TableColumn("Project", value: \.project).width(min: 80, ideal: 84)
                TableColumn("Case", value: \.title) { row in
                    ViewThatFits(in: .horizontal) {
                        if row.live != nil {
                            Text(row.title + " · " + row.reference).fixedSize()
                            Text(row.title.replacingOccurrences(of: "PIN submission", with: "PIN")
                                + " · " + row.reference.prefix(4)).fixedSize()
                        }
                        Text(row.title).lineLimit(1)
                    }.help(row.title + " " + row.reference)
                }.width(min: 98, ideal: 115)
                TableColumn("Received", value: \.received) { row in
                    Text(row.received == .distantPast ? "—" : row.received.formatted(date: .numeric, time: .shortened))
                        .monospacedDigit().help(inbox == nil ? "First seen on this Mac" : "Sample received")
                }.width(min: 145, ideal: 148)
                TableColumn("Status", value: \.status) { row in
                    Label(row.status, systemImage: row.folder.symbol).accessibilityLabel(row.status)
                }.width(min: 156, ideal: 158)
            }
        }
    }

    @ViewBuilder private func sampleAction(_ row: QueueRow) -> some View {
        if row.folder == .review || row.folder == .resolved {
            Button(row.folder == .resolved ? "Reopen" : "Mark as Resolved") {
                inbox?.setResolved(row.folder == .review, for: row.id)
            }
        }
        Button(archived ? "Restore to Inbox" : "Archive") {
            inbox?.moveSample(row.id)
        }
    }

    private var content: some View {
        VSplitView {
            table
                .contextMenu(forSelectionType: String.self) { ids in
                    if let row = rows.first(where: { ids.contains($0.id) }) {
                        if let item = row.live {
                            if ids.count == 1, selection == item.id {
                                commands(item.id)
                                Divider()
                            }
                            Button("Inspect Submission…") { status.review(item.candidate, archived: archived) }
                                .disabled(status.working || status.reviewBusy())
                            if !item.links.isEmpty {
                                Divider()
                                ForEach(item.links) { link in Link(destination: link.id) { Text(verbatim: link.title) } }
                            }
                        } else if let item = row.standard {
                            Button("Open Case…") { openCase(item) }
                        } else { sampleAction(row) }
                    }
                } primaryAction: { ids in
                    let row = rows.first(where: { ids.contains($0.id) })
                    if let item = row?.standard { openCase(item) }
                    else if let item = row?.live {
                        status.review(item.candidate, archived: archived)
                    }
                }
                .frame(minHeight: 140, idealHeight: 250)
            detail.frame(minHeight: 230, idealHeight: 320)
        }
    }

    @ViewBuilder private var detail: some View {
        if let row = selected {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("\(row.project)  /  \(row.title)").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                        Spacer()
                        if inbox != nil { Menu("Actions") { sampleAction(row) }.fixedSize() }
                    }
                    Label(row.status, systemImage: row.folder.symbol).accessibilityLabel(row.status).font(.headline)
                        .foregroundStyle(row.folder == .quarantine ? Color.red : row.folder == .review ? Color.blue : Color.primary)
                    if let live = row.live {
                        Text((["Reference " + live.reference, live.person, live.email].filter { !$0.isEmpty }).joined(separator: " · "))
                            .textSelection(.enabled)
                    }
                    if let item = row.standard {
                        Text("\(item.project) · Revision \(item.revision) · " +
                             (item.uuid.isEmpty ? "Manual ZIP" : item.uuid)).textSelection(.enabled)
                    }
                    Text("All diagnostic content remains untrusted.").font(.callout)
                    Text(row.explanation).fixedSize(horizontal: false, vertical: true)
                    Divider()
                    Grid(alignment: .leading, horizontalSpacing: 32, verticalSpacing: 8) {
                        ForEach(row.checks, id: \.0) { name, result in
                            GridRow {
                                Text(name)
                                Label { Text(result) } icon: { resultIcon(result) }
                            }.accessibilityElement(children: .combine)
                        }
                    }
                }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }.id(row.id)
        } else {
            ContentUnavailableView(inbox == nil ? "Select a submission" : "Select a sample", systemImage: "tray")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    @ViewBuilder private var center: some View {
        if centeredImport {
            ContentUnavailableView {
                Label(folder.rawValue, systemImage: folder.symbol)
            } description: {
                if folder == .qr {
                    Text("Import a QRSSMac ZIP for manual inspection. Imported files open separately.")
                } else {
                    Text("Select the encrypted file and its matching receipt together. Imported files open separately.")
                    if status.betaMessage != "No submissions" && status.betaMessage != DropboxStatus.selectionPrompt {
                        Text(status.summary)
                    }
                }
            } actions: {
                Button("Import Submission…", action: importFile).help("Import Submission… (⌘O)")
                if folder == .pi && (!status.configured || status.failed || status.unavailable) {
                    Button("Open Settings", action: settings)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if rows.isEmpty && (externalOnly || controls.projectID != nil) && controls.query.isEmpty {
            ContentUnavailableView("No project cases", systemImage: "tray",
                                   description: Text("Open Project History to import a report."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if inbox == nil && queue.isEmpty && !externalOnly && controls.projectID == nil {
            if archived {
                ContentUnavailableView(status.archiveError ? "Archive unavailable" : "No archived submissions",
                    systemImage: "archivebox",
                    description: Text(status.archiveError ? "Check local storage and try again." :
                        "Select a submission in Inbox and choose Actions → Archive to save both files on this Mac."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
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
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            }
        } else if rows.isEmpty && !queue.contains(where: { $0.matches(folder) }) {
            ContentUnavailableView(archived && queue.isEmpty ? "No archived submissions" : "No submissions in this filter",
                                   systemImage: archived ? "archivebox" : folder.symbol)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if rows.isEmpty {
            ContentUnavailableView.search(text: search.wrappedValue).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            content
            if inbox == nil {
                HStack {
                    if status.reviewBusy() {
                        Text("Inspection in progress…")
                    } else if archived {
                        Text("Saved on this Mac")
                    } else if let id = externalID {
                        Text("Project · " + id).lineLimit(1)
                    } else if externalOnly {
                        Text("Select a case to review its evidence.")
                    } else if status.betaMessage != DropboxStatus.selectionPrompt {
                        Text(status.betaMessage).lineLimit(2)
                    }
                    Spacer()
                    if let item = selected?.live {
                        Menu("Actions") { commands(item.id) }.fixedSize().accessibilityLabel("Submission actions")
                    }
                    Button(selected?.standard == nil ? "Inspect Submission…" : "Open Case…") {
                        if let item = selected?.standard { openCase(item) }
                        else if let item = selected?.live { status.review(item.candidate, archived: archived) }
                    }.keyboardShortcut(.return, modifiers: [.command])
                        .disabled(status.working || status.reviewBusy() || selected == nil)
                }.padding(12)
            }
        }
    }

    @ViewBuilder private var footer: some View {
        if let inbox {
            HStack {
                if inbox.busy { ProgressView().controlSize(.small) }
                Text(inbox.status)
                if let date = inbox.lastCheck {
                    Text(date, style: .time).monospacedDigit().accessibilityLabel("Last sample check \(date.formatted())")
                }
                Spacer()
                Text("Samples: \(rows.count)  ·  Simulation only")
            }.font(.subheadline).padding(.horizontal, 14).frame(height: 33)
        } else {
            HStack {
                if status.working { ProgressView().controlSize(.small) }
                if !queue.isEmpty && folder != .qr { Text("\(rows.count) of \(queue.count)") }
                if let id = externalID {
                    Text(status.progress[id] ?? (status.watching.contains(id) ? "Monitoring" : "Monitoring paused"))
                    Spacer()
                } else if externalOnly {
                    Text(status.discoveryMessage.isEmpty ? "Local projects" : status.discoveryMessage)
                    Spacer()
                } else if status.actionMessage.isEmpty {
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
    }

    var body: some View {
        HSplitView {
            sidebar
            VStack(spacing: 0) {
                header
                Divider()
                center
                Divider()
                footer
            }.frame(minWidth: 600, maxHeight: .infinity)
        }
        .frame(minWidth: 820, minHeight: 570)
        .modifier(LocalActions(status: status, selection: selection, pair: $pair, pending: $pending,
                               message: $status.actionMessage, deletable: $deletable))
        .onChange(of: archived) {
            controls.projectID = nil
            caseSelection = nil
            controls.filter = .all
            controls.query = ""
            selection = nil
            pending = nil
            pair = nil
            status.actionMessage = ""
            if inbox == nil && archived && !status.working { Task { await status.refreshArchives() } }
        }
        .onChange(of: controls.projectID) { caseSelection = nil; selection = nil; pending = nil }
        .onChange(of: folder) { caseSelection = nil; selection = nil; pending = nil; status.actionMessage = "" }
        .onChange(of: contacts) {
            order = contacts ? [KeyPathComparator(\QueueRow.title)] : [KeyPathComparator(\QueueRow.received, order: .reverse)]
        }
        .onChange(of: controls.query) { caseSelection = nil; selection = nil; status.actionMessage = "" }
        .onChange(of: rows.map(\.id)) {
            if selected == nil { selectedKey.wrappedValue = inbox == nil ? nil : rows.first?.id }
        }
    }
}

extension DropboxStatus {
    func perform(_ id: UUID, _ report: MaintenanceReport, reader: BetaReader, reveal: Bool,
                 valid: () -> Bool, pasteboard: NSPasteboard = .general) async -> String {
        let choice = folder
        func current() -> Bool {
            !demo && validateBinding() && self.reader?.namespace == reader.namespace && valid() &&
                choice == folder && !working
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
            try await action.copy(id, report: report, folder: choice, valid: current) {
                pasteboard.clearContents()
                return pasteboard.setString($0, forType: .string)
            }
            return "File link copied."
        } catch { return (error as? ActionBlock)?.message ?? ActionBlock.unavailable.message }
    }
}

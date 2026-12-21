import SwiftUI
import DropboxIntegration

// Keep only presentation metadata for current and saved pairs.
struct InboxRecord {
    let first: Int64
    let check: LocalCheck
    let decision: CaseDecision
    let canChangeResolution: Bool
}

@MainActor @Observable
final class DropboxStatus {
    @ObservationIgnored private var clearFeedback: Task<Void, Never>?
    private var feedback = ""
    var actionMessage: String {
        get { feedback }
        set { showFeedback(newValue) }
    }

    func showFeedback(_ text: String, duration: Duration = .seconds(4)) {
        clearFeedback?.cancel()
        feedback = text
        guard !text.isEmpty else { return }
        clearFeedback = Task { [weak self] in
            do { try await Task.sleep(for: duration) } catch { return }
            guard !Task.isCancelled else { return }
            self?.feedback = ""
        }
    }

    private var navigation = UUID()
    private(set) var scanID = UUID()
    private(set) var folder: SyncFolder?
    private let root: URL
    private var source: Discovery?
    private var task: Task<Void, Never>?
    private(set) var pi = SyncStatus.idle
    private(set) var qr = SyncStatus.idle
    private(set) var checked: Date?
    var checking: Bool { task != nil }

    var alerts: PacketAlerts?
    let demo: Bool
    private let defaults: UserDefaults
    private var watcher: FolderMonitor?
    private var pendingScan: Task<Void, Never>?
    private var watchID = UUID()
    private var rescan = false
    private var retriedChange = false
    private(set) var folderError = ""
    private(set) var lastCheck: Date?
    private(set) var failed = false
    var invalidateReview: ((Set<UUID>, Set<UUID>) -> Void)?
    private var binding: [String: String]?

    // Never apply a result to a replacement account. Rebuild the reader on relaunch.
    @discardableResult
    func validateBinding() -> Bool {
        guard binding != nil || reader != nil else { return !unavailable }
        let saved = defaults.dictionary(forKey: "WsprryPiBetaReader") as? [String: String]
        let stored = reader.flatMap { defaults.data(forKey: "LocalIncoming." + $0.namespace) }
        let mapping = stored.flatMap { try? JSONDecoder().decode(SyncFolder.self, from: $0) }
        let current = mapping.flatMap { $0.belongs(to: reader?.namespace ?? "") ? $0 : nil }
        guard saved == binding, folder == current else {
            alerts?.invalidate()
            records = [:]
            inboxControls.query = ""
            inboxControls.filter = .all
            savedItems = []
            restoredIDs = []
            archivedInvitations = [:]
            archivedDetails = [:]
            navigation = UUID()
            folder = nil
            reader = nil
            unavailable = true
            self.binding = nil
            scanned = []
            updateDetails(SupportBook(), links: [:])
            lastCheck = nil
            invalidateReview?([], [])
            stopWatching()
            betaMessage = "Reader configuration changed. Quit and reopen Support Inbox."
            return false
        }
        return !unavailable
    }

    init(demo: Bool, root: URL, defaults: UserDefaults = .standard) {
        self.demo = demo
        self.root = root
        self.defaults = defaults
    }

    var canCheck: Bool { !demo && configured && !unavailable && !working }
    var monitorLabel: String {
        if monitoring { return "Monitoring folder" }
        if working { return "Checking…" }
        return canCheck ? "Monitoring paused" : "Monitoring off"
    }
    var summary: String {
        if unavailable { return betaMessage }
        if !configured { return "Choose a WsprryPi folder" }
        if candidates.isEmpty && !scanned.isEmpty { return "Inbox is empty" }
        if candidates.isEmpty { return betaMessage }
        return "WsprryPi · \(candidates.count) ready for inspection"
    }
    var lastCheckLabel: String {
        "Last completed check: " + (lastCheck?.formatted() ?? "None")
    }
    var icon: String {
        if working { return "arrow.triangle.2.circlepath" }
        if failed || unavailable || !configured { return "exclamationmark.triangle" }
        if !monitoring { return "pause.circle" }
        return candidates.isEmpty ? "tray" : "tray.full"
    }

    #if DEBUG
    var simulatedCheck: (() async throws -> (SyncStatus, [DirectCandidate]))?
    var simulatedReview: ((DirectCandidate) -> Void)?
    #endif

    var reviewBusy: () -> Bool = { false }
    let inboxControls = InboxControls()
    var showingArchive = false
    private(set) var records = [UUID: InboxRecord]()
    private var savedItems = [DirectCandidate]()
    private var restoredIDs = Set<UUID>()
    var archives: [DirectCandidate] {
        // Keep the private copy reachable when no live scan can supply the restored row.
        let live = Set(scanned.map(\.id))
        return savedItems.filter { !restoredIDs.contains($0.id) || !live.contains($0.id) }
    }
    func canRestore(_ id: UUID) -> Bool {
        scanned.contains { $0.id == id } && archives.contains { $0.id == id }
    }
    private(set) var archiveError = false
    private var archivedInvitations = [UUID: UUID]()
    private(set) var archivedDetails = [UUID: Concern]()
    private var archiveLoad = UUID()
    private var bookRoot = URL.applicationSupportDirectory

    func refreshArchives() async {
        guard let reader, validateBinding() else { return }
        let load = UUID()
        archiveLoad = load
        do {
            let report = try await reader.maintenance()
            guard load == archiveLoad, validateBinding(), self.reader?.namespace == reader.namespace else { return }
            records = Dictionary(uniqueKeysWithValues: report.rows.compactMap { row in
                guard row.complete && (row.current || row.archived) else { return nil }
                return (row.id, InboxRecord(first: row.first, check: row.check, decision: row.decision,
                                            canChangeResolution: row.canChangeResolution))
            })
            let saved = report.rows.filter { $0.complete && $0.archived }
            savedItems = saved.map(\.candidate)
            restoredIDs = Set(saved.filter { !$0.inArchive }.map(\.id))
            archivedInvitations = Dictionary(uniqueKeysWithValues: saved.compactMap { row in
                row.invitationID.map { (row.id, $0) }
            })
            if !archivedInvitations.isEmpty {
                let book = try? BookStore(root: bookRoot, namespace: reader.namespace).load()
                updateDetails(book ?? SupportBook())
            } else { archivedDetails = [:] }
            archiveError = false
        } catch { if load == archiveLoad { archiveError = true } }
    }

    func setResolved(_ resolved: Bool, for id: UUID) {
        guard !demo, !working, !reviewBusy(), validateBinding(), let reader,
              let item = (showingArchive ? archives : candidates).first(where: { $0.id == id }),
              let record = records[id], record.canChangeResolution,
              (record.decision == .resolved) != resolved else { return }
        betaTask = Task {
            defer { finishWork() }
            do {
                let report = try await reader.maintenance()
                guard validateBinding(), !reviewBusy() else { return }
                try await reader.setResolved(resolved, for: item, report: report)
                await refreshArchives()
                guard validateBinding() else { return }
                actionMessage = archiveError ? "Status saved. Check Now to refresh." :
                    (resolved ? "Marked as resolved." : "Reopened for review.")
            } catch {
                await refreshArchives()
                actionMessage = "Could not change review status. Check Now and try again."
            }
        }
    }

    func restore(_ id: UUID) {
        guard !demo, !working, !reviewBusy(), validateBinding(), let reader,
              let item = archives.first(where: { $0.id == id }),
              scanned.contains(where: { $0.id == id }) else { return }
        betaTask = Task {
            defer { finishWork() }
            do {
                let report = try await reader.maintenance()
                guard validateBinding() else { return }
                try await reader.restore(item, report: report)
                await refreshArchives()
                guard !archiveError, validateBinding() else { throw ActionBlock.unavailable }
                actionMessage = "Restored to Inbox."
            } catch { actionMessage = "Check the original files and try Check Now." }
        }
    }

    func archive(_ id: UUID) {
        guard !demo, !working, !reviewBusy(), validateBinding(), let reader,
              let item = candidates.first(where: { $0.id == id }),
              !archives.contains(where: { $0.id == id }) else { return }
        betaTask = Task {
            defer { finishWork() }
            do {
                let report = try await reader.maintenance()
                guard validateBinding(), let row = report.rows.first(where: { $0.id == id && $0.current })
                else { throw ActionBlock.unavailable }
                if row.needsRedemption {
                    actionMessage = "Inspect this PIN submission before archiving."
                    return
                }
                if row.check == .quarantine {
                    actionMessage = "Quarantined submissions cannot be archived."
                    return
                }
                try await reader.archive(item, report: report)
                await refreshArchives()
                guard !archiveError, validateBinding() else { throw ActionBlock.unavailable }
                actionMessage = "Moved to Archived."
            } catch { actionMessage = "Could not archive. Check the files and available space." }
        }
    }

    private func finishWork() {
        betaTask = nil
        if rescan { rescan = false; resumeIfMonitoring() }
    }

    var openReview: ((BetaReader, DirectCandidate, Bool) -> Void)?
    static let selectionPrompt = "Select a submission for inspection."
    var betaMessage = "Choose the folder that receives WsprryPi submissions."
    private(set) var configured = false
    var unavailable = false
    private(set) var reader: BetaReader?
    private var betaTask: Task<Void, Never>?
    private var scanned = [DirectCandidate]()
    var candidates: [DirectCandidate] {
        let hidden = Set(archives.map(\.id))
        return scanned.filter { !hidden.contains($0.id) }
    }
    private var invitationsByStem = [String: UUID]()
    private(set) var pinDetails = [String: Concern]()

    func updateDetails(_ book: SupportBook, links: [String: UUID]? = nil) {
        if let links { invitationsByStem = links }
        let records = Dictionary(uniqueKeysWithValues: book.records.flatMap { record in
            record.invitations.map { ($0, record) }
        })
        pinDetails = invitationsByStem.compactMapValues { records[$0] }
        archivedDetails = archivedInvitations.compactMapValues { records[$0] }
    }

    var working: Bool { betaTask != nil }
    private(set) var monitoring = false

    func prepareBeta(storageRoot: URL = .applicationSupportDirectory) {
        guard !demo, reader == nil, !configured else { return }
        bookRoot = storageRoot
        let config = defaults.dictionary(forKey: "WsprryPiBetaReader")
        #if DEBUG
        if simulatedCheck != nil {
            configured = true
            binding = config as? [String: String]
            if defaults.string(forKey: "WsprryPiMonitoring") == "offline-shell" { resume() }
            return
        }
        #endif
        do {
            let value: BetaReader
            if let config {
                guard let app = config["app"] as? String, let account = config["account"] as? String,
                      let incoming = config["incoming"] as? String, config.count == 3 else { throw SyncError.invalid }
                binding = ["app": app, "account": account, "incoming": incoming]
                value = try BetaReader(root: storageRoot, app: app, account: account, incoming: incoming)
            } else {
                value = try BetaReader(root: storageRoot)
            }
            reader = value
            Task { await refreshArchives() }
            guard let data = defaults.data(forKey: "LocalIncoming." + value.namespace) else { return }
            let choice = try JSONDecoder().decode(SyncFolder.self, from: data)
            guard choice.belongs(to: value.namespace) else {
                throw SyncError.folderIdentity
            }
            folder = choice
            configured = true
            if defaults.string(forKey: "WsprryPiMonitoring") == value.namespace { resume() }
            else { checkBeta() }
        } catch {
            unavailable = reader == nil
            betaMessage = "Check local storage and choose the project folder again."
        }
    }

    private func stopWatching() {
        watchID = UUID()
        pendingScan?.cancel()
        pendingScan = nil
        watcher = nil
        monitoring = false
        rescan = false
        retriedChange = false
    }

    func pause() {
        guard !demo, validateBinding() else { return }
        defaults.removeObject(forKey: "WsprryPiMonitoring")
        stopWatching()
        alerts?.invalidate()
    }

    func resume() {
        guard canCheck, validateBinding(), !monitoring else { return }
        let token = watchID
        do {
            if let reader, let folder {
                watcher = try FolderMonitor(folder) { [weak self] in
                    Task { @MainActor in self?.changed(token) }
                }
                defaults.set(reader.namespace, forKey: "WsprryPiMonitoring")
            } else {
                #if DEBUG
                guard simulatedCheck != nil else { return }
                defaults.set("offline-shell", forKey: "WsprryPiMonitoring")
                #else
                return
                #endif
            }
            monitoring = true
            checkBeta()
        } catch {
            failed = true
            scanned = []
            betaMessage = "Cannot monitor this folder. Check access or choose it again."
        }
    }

    private func changed(_ token: UUID) {
        guard monitoring, token == watchID, pendingScan == nil else { return }
        pendingScan = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            guard let self, token == watchID else { return }
            pendingScan = nil
            resumeIfMonitoring()
        }
    }

    func resumeIfMonitoring() {
        guard monitoring else { return }
        if working { rescan = true } else { checkBeta() }
    }

    func checkBeta() { checkFolder(deleting: nil) }

    func deleteArchive(_ id: UUID, originals: FinderSelection?) {
        guard canCheck, !reviewBusy(), showingArchive, validateBinding(), !demo,
              archives.contains(where: { $0.id == id }), !failed,
              canRestore(id) == (originals != nil) else { return }
        if let originals {
            guard originals.available(in: folder, for: id) else {
                actionMessage = ActionBlock.localFiles.message
                return
            }
            do { try originals.moveToTrash() }
            catch {
                actionMessage = (error as? ActionBlock)?.message ?? ActionBlock.localFiles.message
                checkBeta()
                return
            }
        }
        checkFolder(deleting: id)
    }

    private func checkFolder(deleting deletion: UUID?) {
        guard canCheck, validateBinding() else { return }
        scanID = UUID()
        failed = false
        betaMessage = "Checking folder…"
        betaTask = Task {
            defer { finishWork() }
            guard validateBinding() else { return }
            do {
                let (result, items) = try await scan()
                guard validateBinding() else { return }
                if let deletion, let reader {
                    do {
                        let report = try await reader.maintenance()
                        guard validateBinding(), !reviewBusy() else { throw ActionBlock.unavailable }
                        try await reader.deleteSaved(deletion, report: report)
                        scanned.removeAll { $0.id == deletion }
                        savedItems.removeAll { $0.id == deletion }
                        actionMessage = "Moved submission to Trash."
                    } catch {
                        actionMessage = "Could not remove the private copy. Check Archived and Trash."
                    }
                }
                switch result {
                case .current(_, let unmatched):
                    let skipped = await reader?.skipped ?? 0
                    if skipped > 0 { betaMessage = "\(skipped) unavailable or invalid files. Check local copies." }
                    else if unmatched > 0 { betaMessage = "\(unmatched) awaiting a matching file." }
                    else { betaMessage = items.isEmpty ? "No submissions" : Self.selectionPrompt }
                case .review: betaMessage = items.isEmpty ? "Check intake files and local storage." : Self.selectionPrompt
                case .more: scanned = []; betaMessage = "More changes pending."; return
                case .offline: throw SyncError.offline
                default: throw SyncError.invalid
                }
                await refreshArchives()
                guard validateBinding() else { return }
                guard !archiveError else { throw SyncError.invalid }
                retriedChange = false
                lastCheck = Date()
                scanned = items
                let ids = Set(items.map(\.id))
                let retained = Set(savedItems.map(\.id))
                invalidateReview?(ids, retained)
                if monitoring {
                    alerts?.observe(ids.subtracting(retained), namespace: reader?.namespace ?? "offline-shell") { [weak status = self] in
                        status?.validateBinding() == true && status?.monitoring == true
                    }
                }
            } catch {
                guard validateBinding() else { return }
                if deletion != nil { actionMessage = "Could not refresh. Check Archived and Trash." }
                failed = true
                scanned = []
                invalidateReview?([], [])
                if error as? SyncError == .changed {
                    betaMessage = "Files changed during the scan. Check again."
                    if monitoring && !retriedChange {
                        retriedChange = true
                        changed(watchID)
                    }
                } else if error as? SyncError == .offline {
                    betaMessage = "Folder temporarily unavailable."
                } else {
                    stopWatching()
                    betaMessage = "Cannot read the project folder. Check local access or choose it again."
                }
            }
        }
    }

    private func scan() async throws -> (SyncStatus, [DirectCandidate]) {
        #if DEBUG
        if let simulatedCheck { return try await simulatedCheck() }
        #endif
        guard let reader, let folder else { throw SyncError.folderIdentity }
        let result = try await reader.check(folder)
        let links = try await reader.knownInvitations()
        guard validateBinding() else { throw SyncError.changed }
        let book = links.isEmpty ? nil : try? BookStore(root: bookRoot, namespace: reader.namespace).load()
        updateDetails(book ?? SupportBook(), links: links)
        return result
    }

    // Older notes may contain opaque application URLs. Resolve exact records only.
    func follow(_ text: String) {
        guard let reader, let token = SubmissionLinkToken(text), !demo, validateBinding(), !reviewBusy() else {
            actionMessage = ActionBlock.unavailable.message
            return
        }
        let nonce = UUID()
        navigation = nonce
        Task {
            await betaTask?.value
            do {
                let history = try await reader.maintenance()
                let id = try history.resolve(token)
                guard nonce == navigation, !working, validateBinding(), !reviewBusy(),
                      let row = history.rows.first(where: { $0.id == id }), row.check != .quarantine
                else { throw ActionBlock.unavailable }
                if row.archived {
                    openReview?(reader, row.candidate, true)
                } else if row.current, candidates.contains(where: { $0.id == id }) {
                    review(row.candidate)
                } else { throw ActionBlock.unavailable }
            } catch {
                if navigation == nonce { actionMessage = ActionBlock.unavailable.message }
            }
        }
    }

    func rememberInvitation(_ id: UUID, for item: DirectCandidate) {
        guard validateBinding(), let reader, candidates.contains(where: { $0.id == item.id }),
              let book = try? BookStore(root: bookRoot, namespace: reader.namespace).load() else { return }
        invitationsByStem[item.stem] = id
        updateDetails(book)
    }

    func chooseFolder(for reader: BetaReader) {
        guard !working, !demo, validateBinding(), self.reader?.namespace == reader.namespace else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.resolvesAliases = false
        panel.message = "Choose the WsprryPi folder containing the original receipts and encrypted submissions."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try setFolder(SyncFolder(url, namespace: reader.namespace)) }
        catch { folderError = "Could not change folders. Choose an accessible folder without aliases or redirects." }
    }

    func setFolder(_ choice: SyncFolder) throws {
        guard !demo, validateBinding(), let reader, choice.belongs(to: reader.namespace), !working,
              !reviewBusy() else { throw SyncError.busy }
        guard choice.accessible else { throw SyncError.folderIdentity }
        folderError = ""
        let data = try JSONEncoder().encode(choice)
        pause()
        defaults.set(data, forKey: "LocalIncoming." + reader.namespace)
        folder = choice
        scanned = []
        invalidateReview?([], [])
        lastCheck = nil
        updateDetails(SupportBook(), links: [:])
        configured = true
        resume()
    }

    func review(_ item: DirectCandidate, archived: Bool = false) {
        let available = archived ? archives : candidates
        guard !demo, !working, !reviewBusy(), validateBinding(), let current = available.first(where: {
            $0.id == item.id && $0.stem == item.stem
        }) else { return }
        #if DEBUG
        if let simulatedReview { simulatedReview(current); return }
        #endif
        if let reader { openReview?(reader, current, archived) }
    }

    func refresh() {
        guard demo, !checking else { return }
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
            if !status.demo {
                Section("WsprryPi") {
                    if let reader = status.reader {
                        if let folder = status.folder {
                            Text(folder.location.path).lineLimit(1).truncationMode(.middle)
                                .help(folder.location.path).textSelection(.enabled)
                        }
                        HStack {
                            Button(status.folder == nil ? "Choose Folder…" : "Change Folder…") { status.chooseFolder(for: reader) }
                                .disabled(status.working || status.reviewBusy())
                            if let folder = status.folder {
                                Button("Show in Finder") {
                                    if folder.accessible { NSWorkspace.shared.activateFileViewerSelecting([folder.location]) }
                                }.disabled(!folder.accessible)
                            }
                        }
                        Toggle("Monitor for new submissions", isOn: Binding(
                            get: { status.monitoring }, set: { $0 ? status.resume() : status.pause() }))
                            .disabled(!status.configured || status.working)
                    }
                    if !status.folderError.isEmpty { Text(status.folderError).font(.callout) }
                    else if status.failed || !status.configured { Text(status.betaMessage).font(.callout) }
                }
                Section("QRSSMac") { Text("Import ZIP files manually.") }
            }
            if status.demo {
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
    var status: DropboxStatus?
    @State private var book = SupportBook()
    @State private var draft = Concern()
    @State private var ready = false
    @State private var last: UUID?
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
            status?.updateDetails(next)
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
            TextField("Name", text: $draft.name)
            TextField("Callsign", text: Binding(get: { draft.callsign ?? "" }, set: { draft.callsign = $0.isEmpty ? nil : $0 }))
            TextField("Email", text: Binding(get: { draft.email ?? "" }, set: { draft.email = $0.isEmpty ? nil : $0 }))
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

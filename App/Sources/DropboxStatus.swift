import IntakePersistence
import IntakeSecurity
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
            inboxControls.projectID = nil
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

    private var installation: String?
    private(set) var parent: SyncFolder?
    private(set) var dismissed = [SyncFolder]()
    private(set) var candidatesForSetup = [SyncFolder]()
    private(set) var discoveryMessage = ""
    private(set) var bindings = [String: SyncFolder]()
    @ObservationIgnored private var discoveryTimer: Task<Void, Never>?
    private var privateRoot: URL { root.deletingLastPathComponent().appendingPathComponent("Support Inbox") }

    var projectSnapshot = [DefinitionRecord]()
    private(set) var standardInbox = [String: [StandardCase]]()
    private var refreshTokens = [String: UUID]()

    func refreshCases(_ id: String) async {
        guard !demo, let reviewer = standardReviewer else { return }
        let token = UUID()
        refreshTokens[id] = token
        let items = try? await reviewer.history(id)
        guard refreshTokens[id] == token else { return }
        standardInbox[id] = items
        if items == nil { progress[id] = "Case history unavailable. Check local storage." }
    }
    var standardReviewer: ManualInspection?
    private(set) var pendingKeys = [String: ProjectKey]()
    private(set) var keys = [String: ProjectKey]()
    private(set) var watching = Set<String>()
    private(set) var progress = [String: String]()
    private var positions = [String: Int]()
    private var workers = [String: Task<Void, Never>]()
    private var generations = [String: UUID]()
    private(set) var session = UUID()
    private(set) var unlocked = true

    func lockStandardReview() {
        unlocked = false
        session = UUID()
        for id in watching { generations[id] = UUID() }
        for worker in workers.values { worker.cancel() }
    }

    func unlockStandardReview() {
        unlocked = true
        session = UUID()
        scanParent()
    }

    func approved(_ key: ProjectKey, _ token: UUID) -> Bool {
        unlocked && session == token && keys[key.project] == key
    }

    func setPinnedTool(_ file: URL, pin: String, keygen: Bool) throws {
        guard !demo, parent?.overlaps(file) != true else { throw VerificationError.denied }
        let tool = try Age(executable: file, sha256: pin)
        try tool.validateExecutable()
        let prefix = keygen ? "StandardKeygen" : "StandardAge"
        defaults.set(file.path, forKey: prefix + "Path")
        defaults.set(pin, forKey: prefix + "SHA256")
        session = UUID()
    }

    func tool() throws -> Age {
        guard let path = defaults.string(forKey: "StandardAgePath"), path.hasPrefix("/"),
            let pin = defaults.string(forKey: "StandardAgeSHA256")
        else { throw VerificationError.executable }
        return try Age(executable: URL(fileURLWithPath: path), sha256: pin)
    }

    func enroll(_ id: String, label: String, recipient: String, file: URL) async throws {
        guard !demo, unlocked, pendingKeys[id] == nil, let reviewer = standardReviewer, keys[id] == nil,
            !keys.values.contains(where: { $0.recipient == recipient }),
            let path = defaults.string(forKey: "StandardKeygenPath"), path.hasPrefix("/"),
            let pin = defaults.string(forKey: "StandardKeygenSHA256")
        else { throw VerificationError.unapprovedKey }
        guard
            !file.pathComponents.contains(where: {
                $0.lowercased().hasPrefix("dropbox") || $0 == "CloudStorage"
            }),
            parent?.overlaps(file) != true, folder?.overlaps(file) != true
        else { throw VerificationError.denied }
        let token = session
        try tool().validateExecutable()
        let key = try await ProjectKey.enroll(
            project: id, label: label, recipient: recipient, file: file,
            keygen: URL(fileURLWithPath: path), pin: pin
        ) { pending in
            try await self.prepareKey(pending, reviewer: reviewer)
        }
        guard token == session, unlocked, keys[id] == nil else {
            try key.revoke()
            throw VerificationError.denied
        }
        try await reviewer.finishKey(key)
        guard token == session, unlocked, keys[id] == nil else { throw VerificationError.denied }
        keys[id] = key
        defaults.set(try JSONEncoder().encode(keys), forKey: "StandardKeyReferences")
        pendingKeys[id] = nil
        defaults.set(try JSONEncoder().encode(pendingKeys), forKey: "StandardPendingKeys")
    }

    private func prepareKey(_ key: ProjectKey, reviewer: ManualInspection) async throws {
        guard pendingKeys[key.project] == nil, keys[key.project] == nil else { throw VerificationError.denied }
        pendingKeys[key.project] = key
        defaults.set(try JSONEncoder().encode(pendingKeys), forKey: "StandardPendingKeys")
        try await reviewer.prepareKey(key)
    }

    func discardPending(_ key: ProjectKey) async throws {
        guard pendingKeys[key.project] == key, keys[key.project] == nil, let reviewer = standardReviewer else {
            throw VerificationError.denied
        }
        try key.revoke()
        try await reviewer.finishKey(key)
        pendingKeys[key.project] = nil
        defaults.set(try JSONEncoder().encode(pendingKeys), forKey: "StandardPendingKeys")
    }

    func revoke(_ key: ProjectKey) throws {
        guard keys[key.project] == key else { throw VerificationError.denied }
        monitor(key.project, enabled: false)
        try key.revoke()
        keys[key.project] = nil
        defaults.set(try JSONEncoder().encode(keys), forKey: "StandardKeyReferences")
    }

    func monitor(_ id: String, enabled: Bool) {
        workers[id]?.cancel()
        generations[id] = UUID()
        if enabled, let installation, keys[id] != nil, bindings[id]?.accessible == true {
            defaults.set(installation, forKey: "StandardInstallation")
            watching.insert(id)
        } else {
            watching.remove(id)
            progress[id] = "Monitoring paused"
        }
        defaults.set(Array(watching), forKey: "StandardWatching")
        if enabled { scanParent() } else { updateHints() }
    }

    #if DEBUG
    func exerciseMonitor(_ project: String, key: ProjectKey) async throws {
        guard CommandLine.arguments.contains("--shell-check") || CommandLine.arguments.contains("--check-external-projects"), let reviewer = standardReviewer,
            let child = bindings[project], child.location.path.hasPrefix("/private/tmp/Support Inbox Fixtures-"),
            key.project == project, key.label == "test-key" else { throw SyncError.folderIdentity }
        installation = try await reviewer.installationID()
        keys[project] = key
        monitor(project,enabled:true)
        await workers[project]?.value
    }
    #endif

    private func readPairs(_ id: String, child: SyncFolder) {
        guard let reviewer = standardReviewer, let key = keys[id], key.project == id,
            workers[id] == nil, watching.contains(id), unlocked
        else { return }
        let token = UUID()
        generations[id] = token
        workers[id] = Task {
            defer { workers[id] = nil }
            do {
                guard
                    let record = try await reviewer.installedProjects().first(where: {
                        $0.id == id && $0.enabled
                    }),
                    !Task.isCancelled, generations[id] == token
                else { return }
                let receipts = try child.standardReceipts()
                var pending = 0
                var arrived = Set<UUID>()
                for _ in 0..<min(8, receipts.count) {
                    guard !Task.isCancelled, generations[id] == token, child.accessible,
                        parent?.accessible == true
                    else { return }
                    let index = positions[id, default: 0] % receipts.count
                    positions[id] = index + 1
                    do {
                        let admission = try await reviewer.admitPairWithStatus(
                            receipt: receipts[index], project: record, key: key.label, recipient: key.recipient
                        ) {
                            await MainActor.run {
                                self.generations[id] == token && self.watching.contains(id)
                                    && self.keys[id] == key && self.unlocked && child.accessible
                                    && self.parent?.accessible == true
                            }
                        }
                        if admission.becameReady,
                            let uuid = UUID(uuidString: String(receipts[index].lastPathComponent.prefix(36)))
                        {
                            arrived.insert(uuid)
                        }
                    } catch { pending += 1 }
                }
                guard generations[id] == token else { return }
                await refreshCases(id)
                guard generations[id] == token, standardInbox[id] != nil else { return }
                if !arrived.isEmpty {
                    alerts?.newlyStored(arrived.count) { [weak self = self] in
                        guard let self else { return false }
                        return self.generations[id] == token && self.unlocked && self.watching.contains(id)
                            && self.parent?.accessible == true && child.accessible
                    }
                }
                progress[id] = "Monitoring · \(receipts.count) receipts · \(pending) pending in last batch"
            } catch { progress[id] = "Check access and project settings." }
        }
    }

    @ObservationIgnored private var hints = [String: DispatchSourceFileSystemObject]()
    @ObservationIgnored private var rescanHint: Task<Void, Never>?

    #if DEBUG
    var exerciseMissedEvents = false
    #endif

    private func updateHints() {
        #if DEBUG
        if exerciseMissedEvents {
            for hint in hints.values { hint.cancel() }
            hints.removeAll()
            return
        }
        #endif
        var sources = [String: SyncFolder]()
        if let parent { sources[""] = parent }
        for id in watching { sources[id] = bindings[id] }
        for path in Array(hints.keys) where !sources.values.contains(where: { $0.location.path == path }) {
            hints.removeValue(forKey: path)?.cancel()
        }
        for source in sources.values where hints[source.location.path] == nil && source.accessible {
            let fd = open(source.location.path, O_EVTONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
            guard fd >= 0 else { continue }
            let hint = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd,
                eventMask: [.delete, .rename, .write, .revoke, .attrib], queue: .main)
            hint.setCancelHandler { close(fd) }
            hint.setEventHandler { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self, self.rescanHint == nil else { return }
                    self.rescanHint = Task { [weak self] in
                        try? await Task.sleep(for: .seconds(2))
                        self?.rescanHint = nil
                        self?.scanParent()
                    }
                }
            }
            hints[source.location.path] = hint
            hint.resume()
        }
    }

    func startDiscovery() {
        guard !demo else { return }
        if let data = defaults.data(forKey: "StandardKeyReferences"),
            let saved = try? JSONDecoder().decode([String: ProjectKey].self, from: data)
        {
            keys = saved
        }
        if let data = defaults.data(forKey: "StandardPendingKeys"),
            let saved = try? JSONDecoder().decode([String: ProjectKey].self, from: data)
        {
            pendingKeys = saved
            for id in saved.keys { keys[id] = nil }
            if let clean = try? JSONEncoder().encode(keys) {
                defaults.set(clean, forKey: "StandardKeyReferences")
            }
        }
        Task {
            guard let reviewer = standardReviewer, let token = try? await reviewer.installationID() else {
                return
            }
            installation = token
            projectSnapshot = (try? await reviewer.installedProjects()) ?? []
            for project in projectSnapshot { await refreshCases(project.id) }
            if defaults.string(forKey: "StandardInstallation") == token {
                watching = Set(defaults.stringArray(forKey: "StandardWatching") ?? [])
                scanParent()
            } else {
                defaults.removeObject(forKey: "StandardWatching")
            }
        }
        if let data = defaults.data(forKey:"StandardDismissed"),
           let saved = try? JSONDecoder().decode([SyncFolder].self,from:data) {
            dismissed = saved
        }
        if let data = defaults.data(forKey: "StandardBindings"),
            let saved = try? JSONDecoder().decode([String: SyncFolder].self, from: data)
        {
            bindings = saved
        }
        if let data = defaults.data(forKey: "DiscoveryParent"),
            let saved = try? JSONDecoder().decode(SyncFolder.self, from: data)
        {
            parent = saved
        }
        scanParent()
        scheduleDiscovery()
    }

    func scheduleDiscovery(interval: Duration = .seconds(300)) {
        discoveryTimer?.cancel()
        discoveryTimer = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: interval) } catch { return }
                guard let self else { return }
                self.scanParent()
            }
        }
    }

    func chooseParent() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.resolvesAliases = false
        panel.message =
            "Choose the Support Inbox folder containing application folders. Discovery reads folder names only."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try setParent(url)
        } catch {
            discoveryMessage =
                "Choose a dedicated, accessible parent outside private storage and the WsprryPi reader."
        }
    }

    func setParent(_ url: URL) throws {
        guard !demo else { throw SyncError.folderIdentity }
        let selected = try SyncFolder(url, namespace: "standard")
        _ = try selected.projectFolders(privateRoot: privateRoot, legacy: folder?.location)
        defaults.set(try JSONEncoder().encode(selected), forKey: "DiscoveryParent")
        for id in Array(watching) { monitor(id, enabled: false) }
        parent = selected
        scanParent()
    }

    func scanParent() {
        guard !demo, let parent else { return }
        defer { updateHints() }
        do {
            let children = try parent.projectFolders(privateRoot: privateRoot, legacy: folder?.location)
            for id in Array(watching) {
                guard let child = bindings[id], child.accessible,
                    children.contains(where: { $0.location == child.location })
                else {
                    monitor(id, enabled: false)
                    continue
                }
                readPairs(id, child: child)
            }
            candidatesForSetup = children.filter { child in
                !dismissed.contains(where: { $0.location == child.location && $0.accessible }) &&
                !bindings.values.contains(where: { $0.overlaps(child.location) })
            }
            discoveryMessage = "Last scan \(Date().formatted()) · \(candidatesForSetup.count) need setup"
        } catch {
            for id in Array(watching) { monitor(id, enabled: false) }
            candidatesForSetup = []
            discoveryMessage = "Discovery paused. Check access and the folder identity."
        }
    }

    func dismiss(_ child: SyncFolder?) {
        if let child {
            dismissed = dismissed.filter { $0.accessible }
            if dismissed.count < 64 { dismissed.append(child) }
        } else { dismissed = [] }
        defaults.set(try? JSONEncoder().encode(dismissed),forKey:"StandardDismissed")
        scanParent()
    }

    func unlinkProject(_ id: String) throws {
        var updated = bindings
        updated[id] = nil
        let snapshot = try JSONEncoder().encode(updated)
        monitor(id,enabled:false)
        defaults.set(snapshot,forKey:"StandardBindings")
        bindings = updated
        scanParent()
    }

    func bind(_ child: SyncFolder, to id: String) throws {
        guard !demo, let parent, child.accessible, bindings[id] == nil,
            try parent.projectFolders(privateRoot: privateRoot, legacy: folder?.location).contains(where: {
                $0.location == child.location
            }),
            !bindings.values.contains(where: { $0.overlaps(child.location) })
        else { throw SyncError.folderIdentity }
        var updated = bindings
        updated[id] = child
        defaults.set(try JSONEncoder().encode(updated), forKey: "StandardBindings")
        bindings = updated
        scanParent()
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
        scanParent()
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

    var canCheckInbox: Bool { canCheck || (!demo && parent != nil) }

    func checkInbox() {
        guard !demo else { return }
        scanParent()
        if canCheck { checkBeta() }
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
        guard choice.accessible, !bindings.values.contains(where: { $0.overlaps(choice.location) }),
              parent?.overlaps(choice.location) != true || (parent?.location.pathComponents.count ?? 0) < choice.location.pathComponents.count else { throw SyncError.folderIdentity }
        folderError = ""
        let data = try JSONEncoder().encode(choice)
        pause()
        defaults.set(data, forKey: "LocalIncoming." + reader.namespace)
        folder = choice
        scanParent()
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
    var reviewer: ManualInspection? = nil

    var body: some View {
        Form {
            if !status.demo {
                if let reviewer { LocalProjects(reviewer: reviewer, status: status) }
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

struct LocalProjects: View {
    @State private var query = ""
    let reviewer: ManualInspection
    let status: DropboxStatus
    var historyOnly: Bool = false
    var focusedProject: String? = nil
    var focusedCase: Int64? = nil
    #if DEBUG
    var exerciseConfiguration = false
    #endif
    @State private var candidate: SyncFolder?
    @State private var projectID = ""
    @State private var label = ""
    @State private var historical = [LegacyCase]()
    @State private var installed = [DefinitionRecord]()
    @State private var preview: LocalReview?
    @State private var history = [StandardCase]()
    @State private var selected: String?
    @State private var message = ""
    @State private var running = false

    @State private var useStagedSource = false
    @State private var staged: StagedReview?
    @State private var artwork = [String: ProjectArtwork]()
    @State private var versions = [DefinitionRecord]()

    @ViewBuilder private func image(_ value: ProjectArtwork.Image?, label: String) -> some View {
        if let value, (1...512).contains(value.width), (1...512).contains(value.height),
            value.pixels.count == value.width * value.height * 4,
            let provider = CGDataProvider(data: value.pixels as CFData),
            let image = CGImage(
                width: value.width, height: value.height, bitsPerComponent: 8, bitsPerPixel: 32,
                bytesPerRow: value.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: provider,
                decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        {
            Image(decorative: image, scale: 1).resizable().scaledToFit().frame(width: 48, height: 48)
                .accessibilityLabel(label)
        }
    }

    private func stage(_ project: DefinitionRecord, configuration: Bool, branding: Bool) {
        guard let child = status.bindings[project.id], child.accessible, status.parent?.accessible == true,
            child.location.deletingLastPathComponent().path == status.parent?.location.path
        else {
            message = "Restore access to the original application folder."
            return
        }
        perform {
            let review = try await reviewer.stage(
                project, folder: child.location, configuration: configuration, branding: branding)
            if review.proposed == nil && review.artwork == nil {
                message = "No staged changes found."
            } else {
                useStagedSource = false
                staged = review
            }
        }
    }

    @ViewBuilder private func management(_ project: DefinitionRecord) -> some View {
        HStack {
            image(artwork[project.id]?.icon, label: "Project icon")
            image(artwork[project.id]?.logo, label: "Project logo")
            Menu("Manage Project") {
                if status.bindings[project.id] != nil {
                    Button("Unlink Folder…") {
                        let alert = NSAlert()
                        alert.messageText = "Stop monitoring and unlink " + project.id + "?"
                        alert.informativeText = "This keeps the folder, project, keys, and case history. To change folders, link this ID again in Set Up."
                        alert.addButton(withTitle:"Cancel")
                        alert.addButton(withTitle:"Unlink Folder")
                        if alert.runModal() == .alertSecondButtonReturn { perform { try status.unlinkProject(project.id) } }
                    }
                    Button("Review Configuration and Branding…") {
                        stage(project, configuration: true, branding: true)
                    }
                    Button("Review Configuration Only…") {
                        stage(project, configuration: true, branding: false)
                    }
                    Button("Review Branding Only…") { stage(project, configuration: false, branding: true) }
                }
                Button("Export to Projects") {
                    perform {
                        try await reviewer.exportDefinition(project)
                        message = "Saved \(project.id).json in Projects."
                    }
                }
                Button("Reset Branding") {
                    perform {
                        try await reviewer.resetArtwork(project.id)
                        artwork[project.id] = nil
                    }
                }
                Button("Review Revisions…") {
                    perform { versions = try await reviewer.revisions(project.id) }
                }
                Button(project.enabled ? "Disable Project" : "Enable Manual Review") {
                    perform {
                        status.monitor(project.id, enabled: false)
                        try await reviewer.enable(project, enabled: !project.enabled)
                        installed = try await reviewer.installedProjects()
                    }
                }
            }
        }
        .task(id: project.id) { artwork[project.id] = try? await reviewer.artwork(project.id) }
    }

    private func definitionHash(_ digest: String, label: String = "SHA-256") -> some View {
        // Avoid automatic hyphenation in narrow sheets. Expose the intact value to VoiceOver.
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
            Text(verbatim: String(digest.prefix(32)) + "\n" + String(digest.dropFirst(32)))
                .font(.body.monospaced()).fixedSize()
        }
        .textSelection(.enabled)
        // A grouped VStack exposes AXUnknown without a value on macOS.
        .accessibilityRepresentation { Text(verbatim: label + " " + digest) }
    }

    @ViewBuilder private func reviewSheet(_ review: StagedReview) -> some View {
        let id = review.project.id
        VStack(alignment: .leading, spacing: 12) {
            Text("Review folder changes · \(id)").font(.title2.bold())
            Text(status.bindings[id]?.location.path ?? "Folder unavailable").textSelection(.enabled)
            Text("These files are untrusted. Confirm the producer and project ID independently.")
            ScrollView {
                VStack(alignment: .leading) {
                    if let proposed = review.proposed {
                        if let other = review.localAlternative {
                            Text(
                                "A different local Projects file exists. Cancel and use Reload Definitions to choose it."
                            )
                            definitionHash(other.digest, label: "Local SHA-256")
                            Toggle("Use the folder copy instead", isOn: $useStagedSource)
                        }
                        Text("Configuration · revision \(review.project.revision) → \(proposed.revision)").font(
                            .headline)
                        definitionHash(proposed.digest, label: "Folder SHA-256")
                        Text(String(decoding: proposed.bytes, as: UTF8.self))
                    }
                    if let art = review.artwork {
                        image(art.icon, label: "Proposed icon")
                        Text(art.icon?.source ?? "")
                        image(art.logo, label: "Proposed logo")
                        Text(art.logo?.source ?? "")
                    }
                }.textSelection(.enabled)
            }
            HStack {
                Spacer()
                Button("Cancel") { staged = nil }.keyboardShortcut(.cancelAction)
                Button("Apply Folder Changes…") {
                    if review.proposed != nil && review.localAlternative != nil && !useStagedSource { return }
                    var sample: URL?
                    if let proposed = review.proposed, proposed.bytes != review.project.bytes {
                        guard confirmRules(proposed) else { return }
                        sample = chooseZIP("Synthetic ZIP for \(id)")
                        guard sample != nil else { return }
                    }
                    staged = nil
                    guard let child = status.bindings[id] else { return }
                    perform {
                        try await reviewer.applyStage(review, sample: sample, preferFolder: useStagedSource) {
                            await MainActor.run {
                                status.bindings[id] == child && child.accessible
                                    && status.parent?.accessible == true
                                    && status.parent?.location.path
                                        == child.location.deletingLastPathComponent().path
                            }
                        }
                        installed = try await reviewer.installedProjects()
                        artwork[id] = try await reviewer.artwork(id)
                    }
                }
                .disabled(review.proposed != nil && review.localAlternative != nil && !useStagedSource)
            }
        }.padding().frame(width: 480, height: 400)
    }

    @State private var conflicts = [String]()
    @State private var keyLabel = ""
    @State private var recipient = ""
    @State private var enrolling: String?

    @ViewBuilder private func encryptedControls(_ project: DefinitionRecord) -> some View {
        if let unfinished = status.pendingKeys[project.id] {
            Text("Key setup was interrupted. Monitoring is unavailable.")
            Button("Remove Unfinished Key Reference") {
                perform { try await status.discardPending(unfinished) }
            }
        } else if let key = status.keys[project.id] {
            Text("Recipient · \(key.label)").font(.headline)
            Text(key.recipient).textSelection(.enabled)
            HStack {
                Button("Import Pair…") {
                    let panel = NSOpenPanel()
                    panel.message = "Select the receipt alongside its encrypted ZIP for \(project.id)."
                    panel.allowedContentTypes = [.json]
                    panel.resolvesAliases = false
                    guard panel.runModal() == .OK, let receipt = panel.url else { return }
                    let token = status.session
                    selected = project.id
                    perform {
                        let id = try await reviewer.admitPair(
                            receipt: receipt, project: project, key: key.label, recipient: key.recipient
                        ) {
                            await status.approved(key, token)
                        }
                        message = "Stored case #\(id). Review its history before decrypting."
                    }
                }
                if status.bindings[project.id] != nil {
                    let active = status.watching.contains(project.id)
                    Button(active ? "Pause Monitoring" : "Start Monitoring") {
                        status.monitor(project.id, enabled: !active)
                    }
                }
                Button("Revoke Key…") {
                    let alert = NSAlert()
                    alert.messageText = "Revoke \(key.label) for \(project.id)?"
                    alert.informativeText =
                        "This removes the app’s Keychain copy and stops monitoring. Keep your original identity for recovery."
                    alert.addButton(withTitle: "Cancel")
                    alert.addButton(withTitle: "Revoke")
                    if alert.runModal() == .alertSecondButtonReturn { perform { try status.revoke(key) } }
                }
            }
            if let detail = status.progress[project.id] { Text(detail) }
        } else if enrolling == project.id {
            TextField("Producer key ID", text: $keyLabel)
            TextField("Independently confirmed age recipient", text: $recipient)
            HStack {
                Button("Cancel") { enrolling = nil }
                Button("Choose Private Identity…") {
                    let panel = NSOpenPanel()
                    panel.message =
                        "Store a local Keychain copy for \(project.id) only. Select a private, read-only identity outside synced storage."
                    panel.resolvesAliases = false
                    guard panel.runModal() == .OK, let url = panel.url else { return }
                    perform {
                        try await status.enroll(project.id, label: keyLabel, recipient: recipient, file: url)
                        enrolling = nil
                    }
                }
            }
        } else {
            Button("Enroll Encryption Key…") {
                enrolling = project.id
                recipient = ""
                keyLabel = ""
            }
        }
    }

    private func decryptCase(_ item: StandardCase) {
        guard let key = status.keys[item.project], key.label == item.keyLabel, key.recipient == item.recipient
        else {
            message = "Restore the approved key for this case."
            return
        }
        let panel = NSOpenPanel()
        panel.message = "Select the exact receipt for \(item.uuid)."
        panel.allowedContentTypes = [.json]
        panel.resolvesAliases = false
        guard panel.runModal() == .OK, let receipt = panel.url else { return }
        let token = status.session
        perform {
            let result = try await reviewer.decrypt(
                item, receipt: receipt, age: status.tool(), lookup: { try key.identity() },
                authorized: { await status.approved(key, token) },
                approve: {
                    await MainActor.run {
                        let alert = NSAlert()
                        alert.messageText = "Decrypt case #\(item.id) for \(item.project)?"
                        alert.informativeText =
                            "\(item.uuid)\nKey \(item.keyLabel) · revision \(item.revision)\nThe receipt does not authenticate the sender."
                        alert.addButton(withTitle: "Cancel")
                        alert.addButton(withTitle: "Decrypt Once")
                        return alert.runModal() == .alertSecondButtonReturn
                    }
                })
            message = "Case #\(item.id) · Inventory matched for \(result) payloads."
        }
    }

    private func confirmRules(_ record: DefinitionRecord) -> Bool {
        guard let old = installed.first(where: { $0.id == record.id }),
            let previous = try? StandardReport(definition: old.bytes),
            let proposed = try? StandardReport(definition: record.bytes),
            !previous.inventoryOnly, proposed.inventoryOnly
        else { return true }
        let alert = NSAlert()
        alert.messageText = "Remove required file checks for " + record.id + "?"
        alert.informativeText =
            "Only manifest agreement will be checked. Missing diagnostic files will no longer block a report."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Use Inventory Only")
        return alert.runModal() == .alertSecondButtonReturn
    }

    private func selectTool(_ keygen: Bool) {
        let panel = NSOpenPanel()
        panel.message =
            keygen
            ? "Select the independently installed age-keygen tool."
            : "Select the independently installed age tool."
        guard panel.runModal() == .OK, let file = panel.url else { return }
        let alert = NSAlert()
        alert.messageText = "Verify the tool before use"
        alert.informativeText = "Enter the independently confirmed SHA-256 for " + file.path
        let pin = NSTextField(frame: NSRect(x: 0, y: 0, width: 410, height: 24))
        alert.accessoryView = pin
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Verify and Pin")
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        do {
            try status.setPinnedTool(file, pin: pin.stringValue.lowercased(), keygen: keygen)
            message = "Verified and pinned " + file.lastPathComponent
        } catch { message = "Couldn’t verify that tool. Check its digest and permissions." }
    }

    private func chooseZIP(_ prompt: String) -> URL? {
        let panel = NSOpenPanel()
        panel.title = prompt
        panel.allowedContentTypes = [.zip]
        panel.resolvesAliases = false
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func perform(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !running else { return }
        running = true
        message = ""
        Task {
            defer { running = false }
            do { try await operation() }
            catch VerificationError.denied {
                message = "Approval cancelled or expired. Select the exact receipt and approve again."
            } catch VerificationError.missingIdentity {
                message = "The approved private identity is unavailable. Check Keychain access."
            } catch VerificationError.executable {
                message = "Verify the installed tool and its SHA-256 under Tools."
            } catch InspectionFailure.source {
                message = "The selected source is missing, unsafe, or changed. Restore access and review it again."
            } catch StoreError.conflict {
                message = "The project or evidence conflicts with saved data. Refresh and check Case History."
            } catch {
                preview = nil
                message =
                    "Couldn’t complete the request. Check the source, project ID, revision, and file limits."
            }
            if let current = try? await reviewer.installedProjects() {
                status.projectSnapshot = current
                installed = current
            }
            if let selected {
                await status.refreshCases(selected)
                history = status.standardInbox[selected] ?? []
                conflicts = (try? await reviewer.conflicts(selected)) ?? []
            }
        }
    }

    var body: some View {
        if !historyOnly {
            Section("Application folders") {
                if let parent = status.parent {
                    Text(parent.location.path).textSelection(.enabled)
                }
                HStack {
                    Button("Choose Parent…") { status.chooseParent() }
                    Button("Refresh") { status.scanParent() }.disabled(status.parent == nil)
                    if !status.dismissed.isEmpty { Button("Show Dismissed") { status.dismiss(nil) } }
                }
                if !status.discoveryMessage.isEmpty { Text(status.discoveryMessage) }
                ForEach(status.candidatesForSetup, id: \.location) { child in
                    HStack {
                        Text(child.location.lastPathComponent)
                        Spacer()
                        Button("Dismiss") { status.dismiss(child) }
                        Button("Set Up…") {
                            label = child.location.lastPathComponent
                            projectID = label.lowercased().replacing(/[^a-z0-9]+/, with: "-")
                            candidate = child
                        }
                    }
                }
            }
            .disabled(running)
            .sheet(isPresented: Binding(get: { candidate != nil }, set: { if !$0 { candidate = nil } })) {
                if let child = candidate {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Set up a local project").font(.title2.bold())
                        Text(child.location.path).textSelection(.enabled)
                        TextField("Display name", text: $label)
                        TextField("Permanent project ID", text: $projectID)
                        Text(
                            "Confirm the ID with the producer. This enables manual ZIP review only. Each ZIP needs a manifest listing all payloads."
                        )
                        HStack {
                            Spacer()
                            Button("Cancel") { candidate = nil }.keyboardShortcut(.cancelAction)
                            Button(
                                installed.contains(where: { $0.id == projectID })
                                    ? "Link Existing Project" : "Create Project"
                            ) {
                                let id = projectID
                                let name = label
                                candidate = nil
                                perform {
                                    guard child.accessible, status.parent?.accessible == true else {
                                        throw SyncError.folderIdentity
                                    }
                                    if let existing = installed.first(where: { $0.id == id }) {
                                        guard existing.label == name, status.bindings[id] == nil else {
                                            throw SyncError.folderIdentity
                                        }
                                    } else {
                                        try await reviewer.createManualProject(id: id, label: name)
                                    }
                                    installed = try await reviewer.installedProjects()
                                    try status.bind(child, to: id)
                                }
                            }
                        }
                    }.padding().frame(width: 430)
                }
            }
        }
        Section("Local projects") {
            if historyOnly {
                TextField("Search project name or ID", text: $query)
                if focusedProject == nil && !historical.isEmpty {
                    DisclosureGroup("Historical imports · no definition binding") {
                        ForEach(historical.filter { query.isEmpty || $0.project.rawValue.localizedCaseInsensitiveContains(query) }) { item in
                            Text("#\(item.id) · \(item.project.rawValue) · \(item.disposition)")
                        }
                        Text("Use Import Submission with the original compatible files to inspect again.")
                    }
                }
                Text(
                    "Recorded results reflect earlier checks. A new inspection requires the original evidence.")
            } else {
                HStack {
                    Button("Show Projects Folder") {
                        perform {
                            let folder = try await reviewer.projectsFolder()
                            NSWorkspace.shared.open(folder)
                        }
                    }
                    Button("Reload Definitions") {
                        perform {
                            let review = try await reviewer.previewLocal()
                            if review.records.isEmpty {
                                message = "No JSON definitions in Projects. Installed projects are unchanged."
                            } else {
                                preview = review
                            }
                        }
                    }
                    Menu("Tools") {
                        Button("Pin age…") { selectTool(false) }
                        Button("Pin age-keygen…") { selectTool(true) }
                        Button("Back Up Manual Store…") {
                            let panel = NSSavePanel()
                            panel.nameFieldStringValue = "Support Inbox Backup-" + UUID().uuidString
                            panel.message =
                                "Choose a new private local folder. This backup includes manual originals and blocked evidence."
                            guard panel.runModal() == .OK, let location = panel.url else { return }
                            perform {
                                try await reviewer.backup(to: location)
                                message = "Saved the private manual store backup."
                            }
                        }
                    }
                    if running { ProgressView().controlSize(.small) }
                }
            }
            Text(
                "Reports are untrusted. An inventory match does not identify the sender or prove a report is complete."
            )
            if !message.isEmpty { Text(message).textSelection(.enabled) }
            ForEach(
                installed.filter {
                    (focusedProject == nil || $0.id == focusedProject) &&
                        (query.isEmpty || $0.label.localizedCaseInsensitiveContains(query)
                        || $0.id.localizedCaseInsensitiveContains(query))
                }, id: \.id
            ) { project in
                VStack(alignment: .leading) {
                    Text("\(project.label) · \(project.id)").font(.headline)
                    Text("Revision \(project.revision) · " + (project.enabled ? "Manual ZIP" : "Disabled"))
                    if selected == project.id && history.isEmpty { Text("No recorded cases.") }
                    if !historyOnly {
                        management(project)
                        encryptedControls(project).disabled(!project.enabled)
                    }
                    if focusedCase == nil {
                        HStack {
                            Button("Import ZIP…") {
                                guard let url = chooseZIP("Import for \(project.label) · \(project.id)") else {
                                    return
                                }
                                selected = project.id
                                perform {
                                    let count = try await reviewer.importZIP(url, for: project)
                                    message = "\(project.id) · Inventory matched for \(count) payloads."
                                }
                            }.disabled(!project.enabled)
                            Button("Case History") {
                                selected = project.id
                                history = []
                                perform { history = try await reviewer.history(project.id) }
                            }
                        }
                    }
                    if selected == project.id {
                        if !conflicts.isEmpty {
                            DisclosureGroup("Conflicting deliveries · " + String(conflicts.count)) {
                                Text(
                                    "The original evidence is unchanged. Ask the sender to encrypt again under a new submission UUID."
                                )
                                ForEach(conflicts, id: \.self) { Text($0).textSelection(.enabled) }
                            }
                        }
                        ForEach(history.filter { $0.project == project.id && (focusedCase == nil || $0.id == focusedCase) }) { item in
                            HStack {
                                Text(
                                    "#\(item.id) · r\(item.revision) · \(item.created.formatted()) · \(item.outcome)"
                                )
                                if item.outcome != "blocked" && project.enabled {
                                    if !item.uuid.isEmpty {
                                        Button("Decrypt…") { decryptCase(item) }
                                    } else {
                                        Button("Reinspect") {
                                            perform {
                                                let count = try await reviewer.reopen(item)
                                                message =
                                                    "Case #\(item.id) · Inventory matched for \(count) payloads."
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .disabled(running)
        .task {
            do {
                installed = try await reviewer.installedProjects()
                status.projectSnapshot = installed
                #if DEBUG
                if exerciseConfiguration, let record = installed.first(where: { $0.id == "weather" }) {
                    stage(record, configuration: true, branding: false)
                }
                #endif
                if let focusedProject {
                    selected = focusedProject
                    history = try await reviewer.history(focusedProject)
                    conflicts = try await reviewer.conflicts(focusedProject)
                } else if historyOnly { historical = try await reviewer.legacyHistory() }
            } catch {
                message = "Local project storage is unavailable."
            }
        }
        .sheet(isPresented: Binding(get: { staged != nil }, set: { if !$0 { staged = nil } })) {
            if let staged { reviewSheet(staged) }
        }
        .sheet(isPresented: Binding(get: { !versions.isEmpty }, set: { if !$0 { versions = [] } })) {
            VStack(alignment: .leading) {
                Text("Retained revisions · \(versions.first?.id ?? "")").font(.headline)
                Text(
                    "Select a synthetic ZIP to validate the chosen revision for future cases. Existing cases retain their original revision."
                )
                ScrollView {
                    ForEach(versions, id: \.revision) { version in
                        Text("\(version.label) · r\(version.revision)")
                        definitionHash(version.digest)
                        Button("Use Revision \(version.revision)…") {
                            guard confirmRules(version),
                                let sample = chooseZIP("Synthetic ZIP for \(version.id)")
                            else { return }
                            versions = []
                            perform {
                                try await reviewer.rollback(version, sample: sample)
                                installed = try await reviewer.installedProjects()
                            }
                        }
                    }
                }
                Button("Cancel") { versions = [] }.keyboardShortcut(.cancelAction)
            }.padding().frame(width: 420, height: 360)
        }
        .sheet(isPresented: Binding(get: { preview != nil }, set: { if !$0 { preview = nil } })) {
            if let review = preview {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Review local definitions").font(.title2.bold())
                    Text(
                        "Only the local Projects folder was scanned. Each changed definition requires a synthetic ZIP. Applying changes grants no monitoring or key access."
                    )
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(review.records, id: \.id) { record in
                                let old = installed.first { $0.id == record.id }
                                Text("\(record.label) · Projects/\(record.id).json").font(.headline)
                                let high = review.highest[record.id, default: 0]
                                Text("Active revision \(review.active[record.id, default: 0]) · Highest accepted \(high)")
                                Text(record.revision > high
                                    ? "Apply revision \(record.revision)"
                                    : "Previously accepted revision \(record.revision) · No change")
                                definitionHash(record.digest)
                                if let old { Text("Installed\n" + String(decoding: old.bytes, as: UTF8.self)) }
                                Text("On disk\n" + String(decoding: record.bytes, as: UTF8.self))
                                Divider()
                            }
                        }.textSelection(.enabled)
                    }
                    HStack {
                        Spacer()
                        Button("Cancel") { preview = nil }.keyboardShortcut(.cancelAction)
                        Button(review.changes.isEmpty ? "Done" : "Apply Changes…") {
                            var samples = [String: URL]()
                            for record in review.changes {
                                guard confirmRules(record),
                                    let url = chooseZIP("Synthetic ZIP for \(record.label) · \(record.id)")
                                else { return }
                                samples[record.id] = url
                            }
                            preview = nil
                            perform {
                                try await reviewer.applyLocal(review, samples: samples)
                                installed = try await reviewer.installedProjects()
                                message = "Local definitions are up to date."
                            }
                        }
                    }
                }.padding().frame(width: 520, height: 420)
            }
        }
    }
}

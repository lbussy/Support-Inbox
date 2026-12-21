import Foundation
import Observation

public enum Folder: String, CaseIterable, Identifiable, Sendable {
    case all = "All Projects", pi = "WsprryPi", qr = "QRSSMac"
    case review = "Needs Review", pending = "Pending", quarantine = "Quarantine", resolved = "Resolved"
    public var id: Self { self }
}

public enum Outcome: String, Sendable {
    case ready = "Ready for review", partial = "Partial collection", mismatch = "Hash mismatch"
    case legacy = "Legacy ZIP", waiting = "Awaiting decryption", resolved = "Resolved"

    public var folder: Folder {
        switch self {
        case .ready, .partial, .legacy: .review
        case .mismatch: .quarantine
        case .waiting: .pending
        case .resolved: .resolved
        }
    }

    public var explanation: String {
        switch self {
        case .ready: "All sample checks passed. Maintainer acceptance is still pending."
        case .partial: "Runtime export failed. Review the available app diagnostics."
        case .legacy: "Unencrypted legacy ZIP. No receipt or independent hash is available."
        case .mismatch: "The ciphertext digest differs from the receipt. Keep this sample quarantined."
        case .waiting: "Transport checks passed. Decryption requires maintainer approval."
        case .resolved: "The sample case was accepted and resolved. No files were removed."
        }
    }

    public var results: [String] {
        switch self {
        case .legacy: ["Unavailable", "Unavailable", "Unavailable", "Unencrypted", "Passed"]
        case .mismatch: ["Valid", "Mismatch", "Matched", "Blocked", "Blocked"]
        case .waiting: ["Valid", "Matched", "Matched", "Pending", "Pending"]
        default: ["Valid", "Matched", "Matched", "Successful", "Passed"]
        }
    }
}

public struct Submission: Identifiable, Sendable {
    public let id: String
    public let project: String
    public let received: Date
    public let outcome: Outcome
    public fileprivate(set) var resolved: Bool
    private var reviewOutcome: Outcome { outcome == .resolved ? .ready : outcome }
    public var folder: Folder { resolved ? .resolved : reviewOutcome.folder }
    public var status: String { resolved ? Outcome.resolved.rawValue : reviewOutcome.rawValue }
    public var explanation: String {
        guard resolved else { return reviewOutcome.explanation }
        switch outcome {
        case .legacy, .partial: return outcome.explanation
        default: return Outcome.resolved.explanation
        }
    }

    public init(_ id: String, project: String, received: Date, outcome: Outcome) {
        self.id = id
        self.project = project
        self.received = received
        self.outcome = outcome
        resolved = outcome == .resolved
    }
}

public struct StorageSummary: Equatable, Sendable {
    public let stored: Int64
    public let reserved: Int64
    public let outstanding: Int
    public let unmatched: Int

    public init(stored: Int64, reserved: Int64, outstanding: Int, unmatched: Int) {
        self.stored = stored
        self.reserved = reserved
        self.outstanding = outstanding
        self.unmatched = unmatched
    }
}

public protocol SampleSource: Sendable {
    func check() async throws
    func prepare() async throws -> [String]
    func storage() async throws -> StorageSummary?
}

public extension SampleSource {
    func prepare() async throws -> [String] { [] }
    func storage() async throws -> StorageSummary? { nil }
}

@MainActor @Observable
public final class Inbox {
    public private(set) var items: [Submission]
    public var folder: Folder = .review { didSet { reconcile() } }
    public var query = "" { didSet { reconcile() } }
    public var selection: String?
    public private(set) var storage: StorageSummary?
    public private(set) var paused = false
    public private(set) var busy = false
    public private(set) var lastCheck: Date?
    public private(set) var failed = false
    public private(set) var activity = ["Sample inbox loaded"]
    private let source: any SampleSource
    @ObservationIgnored private var job: Task<Void, Never>?
    @ObservationIgnored private var timer: Task<Void, Never>?

    public init(items: [Submission], source: any SampleSource) {
        self.items = items.sorted { $0.received > $1.received }
        self.source = source
        reconcile()
    }

    // Demo placement is session-only. Menu-bar counts always use the Inbox.
    private var saved = Set<String>()
    public var showingArchive = false {
        didSet {
            folder = .all
            query = ""
            reconcile()
        }
    }

    public func setResolved(_ resolved: Bool, for id: String) {
        guard let item = visible.first(where: { $0.id == id }),
              item.folder == (resolved ? .review : .resolved),
              let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].resolved = resolved
        reconcile()
    }

    public func moveSample(_ id: String) {
        guard visible.contains(where: { $0.id == id }) else { return }
        if showingArchive { saved.remove(id) } else { saved.insert(id) }
        reconcile()
    }

    public func contents(_ folder: Folder, archived: Bool = false) -> [Submission] {
        items.filter { saved.contains($0.id) == archived &&
            (folder == .all || $0.project == folder.rawValue || $0.folder == folder) }
    }

    public var visible: [Submission] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return contents(folder, archived: showingArchive).filter {
            term.isEmpty || "\($0.project) \($0.id) \($0.status)".localizedCaseInsensitiveContains(term)
        }
    }

    public var selected: Submission? { visible.first { $0.id == selection } }
    private func reconcile() {
        if selected == nil { selection = visible.first?.id }
    }

    public var status: String {
        if busy { return "Checking samples…" }
        if paused { return "Monitoring paused" }
        return failed ? "Sample check failed" : "Monitoring samples"
    }

    private func record(_ event: String) {
        activity = [event] + activity.prefix(49)
    }

    public func restoreHistory() async {
        do {
            let history = try await source.prepare()
            storage = try await source.storage()
            activity = Array((activity + history).prefix(50))
        } catch {
            failed = true
            record("Local storage unavailable. Check permissions and free space, then retry.")
        }
    }

    public func check() {
        guard !busy else { return }
        busy = true
        failed = false
        job = Task { [weak self, source] in
            do {
                try Task.checkCancellation()
                try await source.check()
                let summary = try await source.storage()
                guard !Task.isCancelled, let self else { return }
                storage = summary
                lastCheck = Date()
                record("Sample check completed")
            } catch {
                guard !Task.isCancelled, let self else { return }
                failed = true
                storage = nil
                record("Sample check failed. Review local storage and retry.")
            }
            self?.busy = false
        }
    }

    public func monitor(every interval: Duration = .seconds(300)) {
        timer?.cancel()
        guard !paused, interval > .zero else { return }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: interval) } catch { return }
                guard let self, !paused, !Task.isCancelled else { return }
                check()
            }
        }
    }

    public func toggleMonitoring() {
        paused.toggle()
        if paused { stop() } else { monitor() }
        record(paused ? "Monitoring paused" : "Monitoring resumed")
    }

    public func stop() {
        timer?.cancel()
        job?.cancel()
        busy = false
    }
}

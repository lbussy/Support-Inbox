import Foundation
import IntakeCore
import IntakePersistence

/// The persisted records are inert simulation markers. No displayed outcome is a trust decision.
public actor LocalSamples: SampleSource {
    private let root: URL
    private var store: Coordinator?

    public init(root: URL) { self.root = root }

    private func open() throws -> Coordinator {
        if let store { return store }
        let ledger = try Coordinator(root: root)
        store = ledger
        return ledger
    }

    public func prepare() async throws -> [String] {
        let ledger = try open()
        return try await ledger.history().prefix(50).map { "Local sample · " + $0 }
    }

    public func storage() async throws -> StorageSummary? {
        let usage = try await open().usage()
        return StorageSummary(stored: usage.stored, reserved: usage.reserved,
                              outstanding: usage.outstanding, unmatched: usage.unmatchedFiles)
    }

    public func check() async throws {
        try await Samples().check()
        let ledger = try open()
        var blocked = false
        for project in Project.allCases {
            try Task.checkCancellation()
            do {
                try await process(project, in: ledger)
            } catch {
                try Task.checkCancellation()
                blocked = true
            }
        }
        if blocked { throw StoreError.unavailable }
    }

    private func process(_ project: Project, in ledger: Coordinator) async throws {
        // One stable marker per profile, independent of the six illustrative UI rows.
        let key: UInt8 = switch project {
        case .wsprrypi: 1
        case .qrssmac: 2
        }
        guard let identity = UUID(uuidString: "00000000-0000-4000-8000-00000000000\(key)"),
              let artifact = UUID(uuidString: "00000000-0000-4000-9000-00000000000\(key)")
        else { throw StoreError.conflict }
        let data = Data([0x53, 0x49, 0, key])
        let item = Declaration(project: project, identity: identity, revision: 1,
                               artifact: artifact, bytes: Int64(data.count))
        let id = try await ledger.admit(item)
        let state = try await ledger.snapshot(id)
        if state.job == "done" { return }
        guard state.job != "blocked" else { throw StoreError.unavailable }
        let lease = try await ledger.claim(id)
        do {
            try await ledger.finish(lease, data: data)
        } catch {
            try await ledger.fail(lease)
            throw error
        }
    }
}

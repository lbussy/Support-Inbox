import Foundation
import IntakePersistence

/// Each feed must already be authenticated to its configured project endpoint.
/// Missing, inconsistent, or expired reports cannot supply a combined balance.
public struct CapacityReport: Sendable {
    public enum State: Equatable, Sendable {
        case missing, stale, invalid
        case current(charged: Int64, ceiling: Int64)
    }

    public let projects: [Project: State]
    public let totalCharged: Int64?

    private struct Snapshot: Decodable {
        let project, environment: String
        let measured, ceiling, limit, generation: Int64
        let active, uncertain, committed, abandoned, quarantine: Int64
    }

    // Mirror the reviewed maximum shares in Services/Cloudflare/src/partition.mjs.
    // Only an intake reallocation can change the original project ceiling.
    private static func withinSchedule(_ report: Snapshot, project: Project, qualification: Bool) -> Bool {
        let mib: Int64 = 1024 * 1024
        let base: Int64
        let pilot: Int64
        let extended: Int64
        switch project {
        case .wsprrypi: (base, pilot, extended) = (200, 28, 80)
        case .qrssmac: (base, pilot, extended) = (250, 52, 128)
        }
        if qualification {
            return report.generation <= 2 && report.ceiling <= base * mib
                && report.limit <= (report.generation == 1 ? pilot : extended) * mib
        }
        return report.limit == report.ceiling && (report.generation > 1 || report.ceiling <= base * mib)
    }

    public init(authenticated: [Project: Data], nowMilliseconds: Int64, qualification: Bool,
                generation: Int64 = 1) {
        var results = [Project: State]()
        var sum: Int64 = 0
        var allocated: Int64 = 0
        for project in Project.allCases {
            guard let data = authenticated[project] else { results[project] = .missing; continue }
            guard data.count <= 4096, let report = try? JSONDecoder().decode(Snapshot.self, from: data),
                  report.project == project.rawValue,
                  report.environment == (qualification ? "qualification" : "intake"),
                  report.generation == generation, generation > 0,
                  Self.withinSchedule(report, project: project, qualification: qualification),
                  report.measured > 0, report.measured <= nowMilliseconds,
                  (1...450 * 1024 * 1024).contains(report.ceiling),
                  report.limit > 0, report.limit <= report.ceiling
            else { results[project] = .invalid; continue }
            guard nowMilliseconds - report.measured <= 60_000 else { results[project] = .stale; continue }
            let amounts = [report.active, report.uncertain, report.committed, report.abandoned, report.quarantine]
            guard amounts.allSatisfy({ (0...report.ceiling).contains($0) }) else { results[project] = .invalid; continue }
            let charged = amounts.reduce(0, +)
            guard charged <= report.limit else { results[project] = .invalid; continue }
            allocated += report.ceiling
            results[project] = .current(charged: charged, ceiling: report.limit)
            sum += charged
        }
        projects = results
        let ceilings = results.values.compactMap { state -> Int64? in
            if case .current(_, let ceiling) = state { return ceiling }
            return nil
        }
        let maximum: Int64 = qualification ? (generation == 1 ? 80 : 208) : 450
        totalCharged = allocated <= 450 * 1024 * 1024 && ceilings.count == Project.allCases.count && ceilings.reduce(0, +) <= maximum * 1024 * 1024
            ? sum : nil
    }
}

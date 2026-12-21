import Foundation
import IntakePersistence

enum ArchiveProbe {
    enum Failure: Error { case expectation }
    static func check(_ ok: Bool) throws { if !ok { throw Failure.expectation } }

    static func run(root: URL) async throws {
        let fm = FileManager.default
        let store = root.appendingPathComponent("manual")
        let manual = ManualInspection(root: store)
        let good = root.appendingPathComponent("good")
        for (name, mode) in [("full", CollectionQuality.full), ("optional", .full), ("warning", .full),
                             ("app_only", .application), ("partial", .partial)] {
            let url = good.appendingPathComponent(name + ".zip")
            let report = try await manual.legacyZIP(url)
            try check(report.origin == .legacy && report.quality == mode && !report.duplicate)
            if name == "warning" { try check(report.warnings > 0) }
            try check(report.entries.first { $0.path == "support-summary.txt" }?.preview == "synthetic")
            try check(!report.entries.contains { $0.path.contains("._") })
            let repeatReport = try await manual.legacyZIP(url)
            try check(repeatReport.duplicate && repeatReport.origin == .legacy)
        }
        let restart = root.appendingPathComponent("restart")
        let source = good.appendingPathComponent("partial.zip")
        let initial = try await ManualInspection(root: restart).legacyZIP(source)
        try check(!initial.duplicate)
        let reopened = try await ManualInspection(root: restart).legacyZIP(source)
        try check(reopened.duplicate && reopened.origin == .legacy && reopened.checks == .structure)
        let normal = try Coordinator(root: root.appendingPathComponent("normal"))
        let oversize = Declaration(project: .wsprrypi, identity: UUID(), revision: 1, artifact: UUID(),
                                   bytes: 27 * 1024 * 1024)
        do { _ = try await normal.admit(oversize); throw Failure.expectation } catch StoreError.limit {}
        do { _ = try await normal.ingest([oversize], project: .wsprrypi, after: 0); throw Failure.expectation }
        catch StoreError.limit {}
        let receipt = try Receipt(Data(contentsOf: root.appendingPathComponent("pi/receipt")), project: .wsprrypi)
        let tar = try Data(contentsOf: root.appendingPathComponent("valid.tar.gz"))
        let report = try await Inspector.shared.inspect(tar, project: .wsprrypi, receipt: receipt,
                                                        origin: .localPair, duplicate: false)
        try check(report.entries.count == 2 && report.checks == .structure)
        var expired = ArchiveReader(pi: true, deadline: .now - .seconds(1))
        do { try expired.tar(tar); throw Failure.expectation } catch InspectionFailure.limit {}
        let bad = try fm.contentsOfDirectory(at: root.appendingPathComponent("bad"), includingPropertiesForKeys: nil)
        try check(bad.count >= 45)
        for url in bad {
            if url.pathExtension == "zip" {
                do { _ = try await manual.legacyZIP(url); throw Failure.expectation }
                catch ImportFailure.quarantined {}
                catch ImportFailure.alreadyBlocked {}
                do { _ = try await manual.legacyZIP(url); throw Failure.expectation }
                catch ImportFailure.alreadyBlocked {}
            } else {
                let data = try Data(contentsOf: url)
                do {
                    _ = try await Inspector.shared.inspect(data, project: .wsprrypi, receipt: receipt,
                                                           origin: .localPair, duplicate: false)
                    throw Failure.expectation
                } catch is InspectionFailure {}
            }
        }
        for folder in ["Staging", "Retained/QRSSMac", "Retained/WsprryPi"] {
            try check(try fm.contentsOfDirectory(atPath: store.appendingPathComponent(folder).path).isEmpty)
        }
        try check(!fm.fileExists(atPath: root.appendingPathComponent("escape").path))
        print("Native ZIP modes, optional evidence, TAR, duplicate and quarantine checks passed. Rejected \(bad.count) archives.")
    }
}

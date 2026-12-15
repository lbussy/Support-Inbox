// Synthetic inventory only. Compile with the pinned producer's manifest types.
import Foundation

@main
struct ManifestFixture {
    static func main() throws {
        for mode in [SupportBundleMode.full, .appOnly, .partial] {
            let root = URL(fileURLWithPath: "runs/" + mode.rawValue, isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            var inventory = SupportBundleArtifactCollector()
            if mode == .full {
                try Data("synthetic".utf8).write(to: root.appendingPathComponent("bundle-summary.txt"))
            }
            inventory.recordRuntimeArtifacts(in: root, mode: mode)
            inventory.write(logicalName: "support_summary",
                            to: root.appendingPathComponent("support-summary.txt"),
                            requirement: .required) { Data("synthetic".utf8) }
            inventory.copy(logicalName: "selected_configuration", from: nil,
                           to: root.appendingPathComponent("config.json"))
            let config = SupportBundleArtifactCollector.configurationRecord(
                configurationURL: nil, artifact: inventory.records.last!)
            inventory.recordAppArtifact(logicalName: "support_bundle_manifest",
                                        path: SupportBundleManifest.filename,
                                        requirement: .required, status: .included)
            let export = SupportBundleRuntimeExportRecord(
                attempted: mode != .appOnly, succeeded: mode == .full,
                terminationReason: mode == .appOnly ? nil : "exit",
                terminationStatus: mode == .appOnly ? nil : (mode == .full ? 0 : 1))
            let manifest = SupportBundleManifest(
                bundleMode: mode, generatedAt: "2026-01-01T00:00:00Z", appVersion: "1.0-test",
                runtimeExport: export, selectedConfiguration: config, artifacts: inventory.records)
            try manifest.jsonData().write(to: root.appendingPathComponent(SupportBundleManifest.filename))
        }
    }
}

import Foundation
import IntakePersistence

// The two v1 manifests use only integers, booleans, strings, arrays, objects, and null.
// Limit recursion and reject duplicate decoded keys before dictionary insertion.
private enum Value {
    case object([String: Value]), array([Value]), text(String), integer(Int), boolean(Bool), null
    var text: String? { if case .text(let s) = self { return s }; return nil }
    var number: Int? { if case .integer(let n) = self { return n }; return nil }
    var flag: Bool? { if case .boolean(let b) = self { return b }; return nil }
    var list: [Value]? { if case .array(let a) = self { return a }; return nil }
    var isNull: Bool { if case .null = self { return true }; return false }

    func fields(_ required: String, optional: String = "") throws -> [String: Value] {
        let keys = Set(required.split(separator: " ").map(String.init))
        let extras = Set(optional.split(separator: " ").map(String.init))
        guard case .object(let d) = self, keys.isSubset(of: d.keys),
              Set(d.keys).isSubset(of: keys.union(extras)) else { throw InspectionFailure.manifest }
        return d
    }
}

private struct Document {
    var bytes: ArraySlice<UInt8>
    let bad = InspectionFailure.manifest

    mutating func take(_ byte: UInt8) -> Bool {
        while let b = bytes.first, [9,10,13,32].contains(b) { bytes.removeFirst() }
        guard bytes.first == byte else { return false }
        bytes.removeFirst()
        return true
    }

    mutating func string() throws -> String {
        guard take(34) else { throw bad }
        let original = bytes
        let start = bytes.startIndex
        while let b = bytes.popFirst() {
            if b == 34 {
                var raw = Data([34])
                raw.append(contentsOf: original[start..<bytes.startIndex])
                guard let value = try? JSONDecoder().decode(String.self, from: raw) else { throw bad }
                return value
            }
            if b == 92 { guard bytes.popFirst() != nil else { throw bad } }
        }
        throw bad
    }

    mutating func parse(_ depth: Int = 0) throws -> Value {
        guard depth < 12 else { throw bad }
        if take(123) {
            var d = [String: Value]()
            if !take(125) {
                repeat {
                    let key = try string()
                    guard d[key] == nil, take(58) else { throw bad }
                    d[key] = try parse(depth + 1)
                } while take(44)
                guard take(125) else { throw bad }
            }
            return .object(d)
        }
        if take(91) {
            var a = [Value]()
            if !take(93) {
                repeat { a.append(try parse(depth + 1)) } while take(44)
                guard take(93) else { throw bad }
            }
            return .array(a)
        }
        if bytes.first == 34 { return .text(try string()) }
        for (token, value) in [("true", Value.boolean(true)), ("false", .boolean(false)), ("null", .null)] {
            if bytes.starts(with: token.utf8) {
                bytes = bytes.dropFirst(token.count)
                return value
            }
        }
        let negative = take(45)
        let digits = bytes.prefix { (48...57).contains($0) }
        guard digits.count < 20, digits.count == 1 || digits.first != 48,
              let n = Int(String(decoding: digits, as: UTF8.self)) else { throw bad }
        bytes = bytes.dropFirst(digits.count)
        return .integer(negative ? -n : n)
    }
}

public enum CollectionQuality: String, Sendable {
    case full = "Full collection"
    case application = "Application only · Runtime omitted"
    case partial = "Partial collection · Runtime export failed"
}

extension ArchiveReader {
    func validate(project: Project, receipt: Receipt?) throws -> (CollectionQuality, Int) {
        guard let manifest, !manifest.contains(0), String(data: manifest, encoding: .utf8) != nil else { throw InspectionFailure.manifest }
        var parser = Document(bytes: Array(manifest)[...])
        let value = try parser.parse()
        guard !parser.take(0), parser.bytes.isEmpty else { throw InspectionFailure.manifest }
        switch project {
        case .wsprrypi:
            guard let receipt else { throw InspectionFailure.correlation }
            return try pi(value, receipt)
        case .qrssmac: return try qr(value, receipt)
        }
    }

    private func pi(_ value: Value, _ receipt: Receipt) throws -> (CollectionQuality, Int) {
        let bad = InspectionFailure.manifest
        let d = try value.fields("schema_version contract_version project_id project_version case_id created_at_utc " +
                                 "collection_options privacy_categories support_context collection_warnings files")
        guard d["schema_version"]?.number == 1, d["contract_version"]?.number == 1,
              d["project_id"]?.text == "wsprrypi", let version = d["project_version"]?.text,
              (1...128).contains(version.unicodeScalars.count),
              d["created_at_utc"]?.text?.matches("[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z") == true,
              let warnings = d["collection_warnings"]?.list, warnings.allSatisfy({ $0.text != nil }),
              d["privacy_categories"]?.list?.allSatisfy({ $0.text != nil }) == true,
              let options = try d["collection_options"]?.fields("configuration_files_included full_logs_included i2c_probe_requested"),
              options.values.allSatisfy({ $0.flag != nil }),
              let context = try d["support_context"]?.fields("kind issue_url problem_description contact"),
              let list = d["files"]?.list, list.count == files.count - 1 else { throw bad }
        guard d["case_id"]?.text?.utf8.elementsEqual(receipt.caseID.utf8) == true else {
            throw InspectionFailure.correlation
        }
        switch context["kind"]?.text {
        case "existing_github_issue":
            guard let url = context["issue_url"]?.text,
                  url.matches("https://github\\.com/WsprryPi/WsprryPi/issues/[1-9][0-9]{0,9}"),
                  context["problem_description"]?.isNull == true, context["contact"]?.isNull == true else { throw bad }
        case "no_github", "new_github_issue":
            guard context["issue_url"]?.isNull == true,
                  (1...4096).contains(context["problem_description"]?.text?.unicodeScalars.count ?? 0),
                  (1...512).contains(context["contact"]?.text?.unicodeScalars.count ?? 0) else { throw bad }
        default: throw bad
        }
        if let issue = receipt.issue, issue != context["issue_url"]?.text { throw InspectionFailure.correlation }
        var inventory = files
        inventory.removeValue(forKey: manifestName)
        for row in list {
            let record = try row.fields("path size sha256")
            guard let path = record["path"]?.text, let index = inventory.index(forKey: path),
                  inventory[index].key.utf8.elementsEqual(path.utf8) else { throw bad }
            let member = inventory.remove(at: index).value
            guard record["size"]?.number == member.size, record["sha256"]?.text == member.digest else { throw bad }
        }
        return (.full, warnings.count)
    }

    // Native producer v1 logical names and relative destinations. Unrecognized content stays isolated.
    private static let runtimePaths = [
        "runtime_bundle_summary": "bundle-summary.txt", "runtime_status": "status.json",
        "runtime_diagnostics": "diagnostics.json", "sdr_incident_trace": "sdr-incident-trace.json",
        "sdr_incidents": "sdr-incidents.json", "sdr_system_incidents": "sdr-system-incidents.json",
        "live_waterfall": "live.png", "live_waterfall_sidecar": "live.png.json",
        "display_layer": "live.layer.display.png", "display_layer_sidecar": "live.layer.display.png.json",
        "render_manifest": "live.render.json", "waterfall_annotations": "live.layer.display.png.annotations.json",
        "publish_manifest": "manifest.json", "health_snapshot": "health.json",
        "archive_inventory": "archive-inventory.json", "observatory_publish_manifest": "observatory-publish-manifest.json",
        "runtime_log_excerpt": "log-excerpt.txt"
    ]

    private static let applicationPaths = [
        "support_summary": "support-summary.txt", "support_bundle_manifest": "support-bundle-manifest.json",
        "selected_configuration": "config.json", "main_window_screenshot": "QRSSMac-window.png",
        "recent_crash_reports": "crash-reports", "coreaudio_diagnostics": "coreaudio-diagnostics.json",
        "sdr_diagnostics": "sdr-diagnostics.json", "runtime_supervisor_state": "runtime-supervisor.json",
        "agent_lifecycle_events": "agent-lifecycle-events.json", "sdr_incident_trace_app_fallback": "sdr-incident-trace.json",
        "sdr_incidents_app_fallback": "sdr-incidents.json", "sdr_system_incidents_app_fallback": "sdr-system-incidents.json",
        "macos_power_context": "macos-power-context.txt", "sdr_incident_summary": "sdr-incident-summary.txt",
        "sdr_incident_unified_log": "sdr-incident-unified-log.txt", "operator_status": "operator-status.json",
        "app_log": "QRSSMac-app-log.txt", "menu_log": "QRSSMac-menu.log",
        "runtime_supervisor_stdout_log": "QRSSMacAgent.stdout.log", "runtime_supervisor_stderr_log": "QRSSMacAgent.stderr.log",
        "runtime_log": "qrssmac-runtime.log", "runtime_stdout_log": "qrssmac-runtime.stdout.log",
        "runtime_stderr_log": "qrssmac-runtime.stderr.log", "ordinary_log_selection_metadata": "ordinary-log-selection.json",
        "runtime_control": "runtime-control.json", "session_state": "session-state.json",
        "runtime_launch_failure_artifacts": "runtime-launch-summary.txt",
        "sdrplay_service_stderr_log": "sdrplay-service-stderr.txt", "sdrplay_service_stdout_log": "sdrplay-service-stdout.txt",
        "sdrplay_service_stderr_metadata": "sdrplay-service-stderr.metadata.json",
        "sdrplay_service_stdout_metadata": "sdrplay-service-stdout.metadata.json"
    ]

    private func qr(_ value: Value, _ receipt: Receipt?) throws -> (CollectionQuality, Int) {
        let bad = InspectionFailure.manifest
        let d = try value.fields("schema_version bundle_mode generated_at app_version runtime_export " +
                                 "app_enrichment_succeeded selected_configuration artifacts")
        guard d["schema_version"]?.number == 1 else { throw InspectionFailure.unsupported }
        guard let version = d["app_version"]?.text, !version.isEmpty,
              let stamp = d["generated_at"]?.text, Receipt.timestamp(stamp),
              let runtime = try d["runtime_export"]?.fields("attempted succeeded", optional: "termination_reason termination_status"),
              let attempted = runtime["attempted"]?.flag, let succeeded = runtime["succeeded"]?.flag,
              let config = try d["selected_configuration"]?.fields("selected source_exists included status", optional: "bundle_path failure_reason"),
              let selected = config["selected"]?.flag, let exists = config["source_exists"]?.flag,
              let included = config["included"]?.flag, let rows = d["artifacts"]?.list,
              let summary = files["support-summary.txt"], summary.size > 0 else { throw bad }
        if let receipt, receipt.appVersion?.utf8.elementsEqual(version.utf8) != true { throw InspectionFailure.correlation }
        if let reason = runtime["termination_reason"] {
            guard attempted, let kind = reason.text, ["exit", "signal"].contains(kind),
                  !succeeded || kind == "exit" else { throw bad }
        }
        if let code = runtime["termination_status"] {
            guard attempted, let n = code.number, Int32(exactly: n) != nil, !succeeded || n == 0,
                  runtime["termination_reason"]?.text != "exit" || succeeded == (n == 0) else { throw bad }
        }
        let quality: CollectionQuality
        switch d["bundle_mode"]?.text {
        case "full": quality = .full
        case "app_only": quality = .application
        case "partial": quality = .partial
        default: throw InspectionFailure.unsupported
        }
        guard attempted == (quality != .application), succeeded == (quality == .full),
              !exists || selected, !included || (selected && exists),
              config["failure_reason"] == nil || config["failure_reason"]?.text != nil else { throw bad }
        var claimed = Set<String>(), identifiers = Set<String>()
        var failures = 0, appFailed = false, crashBytes = 0
        var crashGroup: String?
        let critical = ["support_summary": "support-summary.txt", "support_bundle_manifest": manifestName]
        for row in rows {
            let item = try row.fields("logical_name owner requirement status", optional: "bundle_path failure_reason")
            guard let name = item["logical_name"]?.text, !name.isEmpty, let owner = item["owner"]?.text,
                  ["app","runtime"].contains(owner), identifiers.insert(owner + "/" + name).inserted,
                  let requirement = item["requirement"]?.text, ["required","conditional"].contains(requirement),
                  let status = item["status"]?.text,
                  ["included","empty","partial","unavailable","skipped","failed","timed_out"].contains(status),
                  item["failure_reason"] == nil || item["failure_reason"]?.text != nil else { throw bad }
            if status == "failed" && owner == "app" { appFailed = true }
            if ["partial","failed","timed_out"].contains(status) ||
                (requirement == "required" && !["included","empty","skipped"].contains(status)) { failures += 1 }
            let path = item["bundle_path"]?.text
            if item["bundle_path"] != nil {
                guard let path else { throw bad }
                _ = try Self.parts(path)
            }
            if let path {
                if name.matches("recent_crash_report_[1-5]") {
                    guard owner == "app", path.matches("crash-reports/(QRSSMacAgent|QRSSMac|qrssmac)([-_][^/]*)?[.](?i:ips|crash)") else { throw bad }
                    if let file = files[path] {
                        crashBytes += file.size
                        guard file.size <= 5 * Self.mib, crashBytes <= 15 * Self.mib else { throw InspectionFailure.limit }
                    }
                } else {
                    let profile = owner == "app" ? Self.applicationPaths : Self.runtimePaths
                    guard profile[name]?.utf8.elementsEqual(path.utf8) == true else { throw bad }
                }
            }
            if name == "recent_crash_reports" { crashGroup = status }
            if owner == "runtime", quality == .application, status == "included" { throw bad }
            if let expected = critical[name] {
                guard owner == "app", requirement == "required", status == "included", path == expected else { throw bad }
            }
            if name == "selected_configuration" {
                guard owner == "app", status == config["status"]?.text, included == (status == "included"),
                      included ? (path == "config.json" && config["bundle_path"]?.text == path) : config["bundle_path"] == nil
                else { throw bad }
            }
            if status == "included" {
                guard let path else { throw bad }
                if name == "recent_crash_reports", path == "crash-reports" {
                    guard files.keys.contains(where: { $0.hasPrefix("crash-reports/") }) else { throw bad }
                } else {
                    guard let idx = files.index(forKey: path), files[idx].key.utf8.elementsEqual(path.utf8),
                          claimed.insert(path).inserted else { throw bad }
                }
            } else if let path, ["partial", "empty", "timed_out", "failed"].contains(status), files[path] != nil {
                claimed.insert(path)
            }
        }
        if crashBytes > 0, !["partial", "failed", "included"].contains(crashGroup ?? "") { throw bad }
        if claimed.contains("runtime-launch-summary.txt") { claimed.insert("runtime-launch-command.txt") }
        guard identifiers.isSuperset(of: ["app/support_summary","app/support_bundle_manifest","app/selected_configuration"]),
              d["app_enrichment_succeeded"]?.flag == !appFailed, Set(files.keys).isSubset(of: claimed),
              included == (files["config.json"] != nil) else { throw bad }
        return (quality, failures)
    }
}

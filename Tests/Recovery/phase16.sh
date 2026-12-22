#!/bin/bash
# Run under the same network-denial profile as run.sh. Faults exist only in private copies.
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
work=$(mktemp -d /private/tmp/support-phase16.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
for module in IntakePersistence IntakeSecurity; do
    mkdir -p "$work/$module"
    cp -R "Packages/$module/Sources" "Packages/$module/Package.swift" "$work/$module/"
    mkdir -p "$work/$module/Tests/${module}Tests"
    touch "$work/$module/Tests/${module}Tests/Empty.swift"
done
cd "$work"
mkdir -p Sources/Recovery
cat > Package.swift <<'EOF'
// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "Recovery", platforms: [.macOS(.v14)],
    dependencies: [.package(path: "IntakeSecurity"), .package(path: "IntakePersistence")],
    targets: [.executableTarget(name: "Recovery", dependencies: ["IntakeSecurity", "IntakePersistence"])])
EOF
python3 - <<'PY'
from pathlib import Path

def inject(module, file, marker, point):
    path = Path(module, "Sources", module, file + ".swift")
    text = path.read_text()
    if text.count(marker) != 1:
        raise SystemExit("Review interruption site " + point)
    fault = 'if CommandLine.arguments.last == "' + point + '" { _exit(86) }'
    path.write_text(text.replace(marker, marker + "\n        " + fault))

inject("IntakeSecurity", "Inspection", "try file.synchronize()", "temporary")
inject("IntakeSecurity", "Inspection", "try publish(data, name: name, in: fd)", "published")
inject("IntakePersistence", "Coordinator",
       'if !valid { try Self.block(db, id: String(id), reason: "quarantine") }', "blocking")
# Model a protected store with marker files named by disposable UUID only.
# Replace the entire Security boundary in this copy and fail if a call remains.
age = Path("IntakeSecurity/Sources/IntakeSecurity/Age.swift")
text = age.read_text()
for call, replacement in [
    ("SecItemAdd(request as CFDictionary, nil)", "try binding.addMarker()"),
    ("SecItemDelete(query as CFDictionary)", "removeMarker()"),
    ("SecItemCopyMatching(request as CFDictionary, &result)", "deniedLookup(request, &result)"),
    ("SecItemCopyMatching(query as CFDictionary, &value)", "deniedLookup(query, &value)")
]:
    if text.count(call) != 1:
        raise SystemExit("Review simulated credential boundary")
    text = text.replace(call, replacement)
if "SecItem" in text.replace("errSecItemNotFound", ""):
    raise SystemExit("Unmocked credential operation")
age.write_text(text + """
private func deniedLookup(_ query: [String: Any], _ result: inout CFTypeRef?) -> OSStatus {
    result = nil
    return errSecInteractionNotAllowed
}
extension ProjectKey {
    private var marker: URL {
        URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(reference.uuidString)
    }
    fileprivate func addMarker() throws -> OSStatus {
        try Data().write(to: marker, options: .withoutOverwriting)
        if CommandLine.arguments.last == "grant" { _exit(86) }
        return errSecSuccess
    }
    fileprivate func removeMarker() -> OSStatus {
        guard FileManager.default.fileExists(atPath: marker.path) else { return errSecItemNotFound }
        do { try FileManager.default.removeItem(at: marker); return errSecSuccess }
        catch { return errSecIO }
    }
}
""")
PY
cat > Sources/Recovery/Probe.swift <<'EOF'
import Foundation
import IntakeSecurity
import IntakePersistence

@main struct Probe {
    static func main() async throws {
        let action = CommandLine.arguments[1]
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Store")
        if action.hasSuffix("grant") {
            let reviewer = ManualInspection(root: root)
            let pending = root.appendingPathComponent("pending.json")
            let env = ProcessInfo.processInfo.environment
            let fixtures = URL(fileURLWithPath: env["INBOX_SYNTHETIC_PAIRS"]!)
            if action == "grant" {
                try await reviewer.createManualProject(id: "weather", label: "Weather")
                let recipient = try String(contentsOf: fixtures.appendingPathComponent("weather.recipient"),
                                           encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
                _ = try await ProjectKey.enroll(project: "weather", label: "test-key", recipient: recipient,
                    file: fixtures.appendingPathComponent("weather.identity"),
                    keygen: URL(fileURLWithPath: env["INBOX_TEST_KEYGEN"]!), pin: env["INBOX_TEST_KEYGEN_PIN"]!) { key in
                        try await reviewer.prepareKey(key)
                        try JSONEncoder().encode(key).write(to: pending, options: .atomic)
                    }
                fatalError("Missed simulated grant interruption")
            }
            let key = try JSONDecoder().decode(ProjectKey.self, from: Data(contentsOf: pending))
            let marker = key.reference.uuidString
            precondition(FileManager.default.fileExists(atPath: marker) == (action == "verify-grant"))
            do { _ = try key.identity(); fatalError("Unexpected lookup") } catch VerificationError.missingIdentity {}
            try key.revoke()
            try await reviewer.finishKey(key)
            precondition(!FileManager.default.fileExists(atPath: marker))
            let record = try await reviewer.installedProjects().first!
            let count = try await reviewer.importZIP(fixtures.appendingPathComponent("weather.zip"), for: record)
            precondition(count == 1)
            try await reviewer.prepareKey(key)
            try await reviewer.finishKey(key)
            print(action, "passed")
            return
        }
        if action.hasSuffix("blocking") {
            let store = try Coordinator(root: root)
            if action == "blocking" {
                try await store.applyDefinitions([DefinitionRecord(id: "weather", revision: 1,
                    label: "Weather", bytes: Data("snapshot".utf8), generation: 0, enabled: true)])
                let id = try await store.saveStandardZIP(Data("original".utf8), project: "weather", generation: 1)
                let generation = try await store.standardOriginal(id, project: "weather").2
                try await store.recordStandardInspection(id, project: "weather", valid: false, generation: generation)
                fatalError("Missed interruption")
            }
            let rows = try await store.standardCases(project: "weather")
            precondition(rows.count == 1 && rows[0].outcome == "pending")
            let original = try await store.standardOriginal(rows[0].id, project: "weather")
            precondition(original.0 == Data("original".utf8))
        } else {
            let reviewer = ManualInspection(root: root)
            let folder = try await reviewer.projectsFolder()
            let review = try await reviewer.previewLocal()
            let installed = try await reviewer.installedProjects()
            precondition(review.records.isEmpty && installed.isEmpty)
            for name in ["wsprrypi", "qrssmac"] {
                let data = try Data(contentsOf: folder.appendingPathComponent(name + ".json"))
                let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
                precondition(object?["id"] as? String == name)
            }
        }
        print(action, "passed")
    }
}
EOF
swift build --disable-sandbox
probe="$(swift build --disable-sandbox --show-bin-path)/Recovery"
for point in temporary published blocking; do
    mkdir "$point"
    (
        cd "$point"
        code=0
        "$probe" "$point" || code=$?
        [[ "$code" == 86 ]]
        if [[ "$point" != blocking ]]; then
            count=$(find Store/Projects -name '*.json' | wc -l)
            if [[ "$point" == temporary ]]; then
                [[ "$count" -eq 0 ]]
            else
                [[ "$count" -eq 1 ]]
                stat -f '%i %N' Store/Projects/*.json > prior
            fi
        fi
        "$probe" "verify-$point"
        "$probe" "verify-$point"
        if [[ "$point" == published ]]; then
            stat -f '%i %N' Store/Projects/*.json | grep -Fx -f prior
        fi
    )
done

if [[ -n "${INBOX_TEST_KEYGEN:-}" ]]; then
    mkdir grant
    (
        cd grant
        touch preexisting
        code=0
        "$probe" grant || code=$?
        [[ "$code" == 86 ]]
        "$probe" verify-grant
        "$probe" recheck-grant
        [[ -f preexisting ]]
    )
fi

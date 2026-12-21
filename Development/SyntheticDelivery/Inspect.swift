import Foundation
import IntakePersistence

struct Disposable: Identities {
    let line: Data
    func lookup(project: Project, key: String) throws -> Data {
        guard project == .wsprrypi, key == "wsprrypi-bundle-2099-01" else { throw VerificationError.binding }
        return line
    }
}

@main struct Inspect {
    static func main() async {
        do {
            let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            let args = CommandLine.arguments
            let age = try Age(executable: URL(fileURLWithPath: args[0]).deletingLastPathComponent().appendingPathComponent("age"), sha256: args[1])
            let identity = Disposable(line: FileHandle.standardInput.readDataToEndOfFile())
            let pair = ManualInspection(root: root.appendingPathComponent("profile"))
            let result = try await pair.direct(
                Data(contentsOf: root.appendingPathComponent("received.age")),
                receipt: Data(contentsOf: root.appendingPathComponent("received.json")),
                issue: args[2] == "issue" ? "477" : nil,
                approvedKeys: ["wsprrypi-bundle-2099-01"], age: age, identities: identity,
                approve: { $0 == args[3] && $1 == "wsprrypi-bundle-2099-01" })
            guard result.fingerprint == args[4], !result.duplicate, result.entries.count == 2,
                  result.warnings == 0, result.quality == .full else { exit(2) }
        } catch let reason as VerificationError { print("Inspection rejected", reason); exit(1) } catch { print("Inspection rejected", String(describing: type(of: error))); exit(1) }
    }
}

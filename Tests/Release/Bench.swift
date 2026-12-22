import Foundation
import InboxSamples
import IntakeCore
import IntakeSecurity

@main struct Bench {
  @MainActor static func main() async throws {
    let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let mode = CommandLine.arguments[1]
    if mode == "hash" {
      let bytes = try Data(contentsOf: cwd.appendingPathComponent("hash.dat"))
      let begin = ContinuousClock.now
      for _ in 0..<10 {
        let fp = Fingerprint.calculate(bytes)
        precondition(
          fp.size == 25 * 1024 * 1024
            && fp.sha256 == "a1df3c56c879f59b19bb679784bb1227add4042f41afddcf6979c14f4886b7a6"
            && fp.dropbox == "4b8600351a4aed9ce4d7288efbe99803d4755f6fd30f3318bfc13c7b33fe7b52")
      }
      print("250 MiB dual hashes", begin.duration(to: .now))
    } else if mode == "inbox" {
      let rows = (0..<10000).map {
        Submission("Testcase-\($0)", project: Folder.pi.rawValue, received: Date(), outcome: .ready)
      }
      let begin = ContinuousClock.now
      let inbox = Inbox(items: rows, source: Samples())
      precondition(inbox.visible.count == 10000)
      print("10000 rows", begin.duration(to: .now))
      for i in 0..<5 {
        let t = ContinuousClock.now
        inbox.query = "Testcase-\(9999-i)"
        precondition(inbox.visible.count == 1)
        print("Filter", t.duration(to: .now))
      }
    } else {
      let path = cwd.appendingPathComponent("weather.zip")
      let store = ManualInspection(root: cwd.appendingPathComponent("store-" + UUID().uuidString))
      try await store.createManualProject(id: "weather", label: "Weather")
      let p = try await store.installedProjects().first!
      let t = ContinuousClock.now
      let n = try await store.importZIP(path, for: p)
      precondition(n == 1)
      print("7 MiB ZIP import", t.duration(to: .now))
    }
  }
}

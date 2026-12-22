import CryptoKit
import Foundation
import Testing

@testable import IntakeSecurity

private let template =
    #"{"schemaVersion":1,"id":"weather","revision":1,"displayName":"Weather","profile":"standard-report-v1","archive":"zip","maxArchiveBytes":8388608}"#

// Independent Python zipfile vectors. Each inventory describes the actual payload.
private let archives = [
    "UEsDBBQAAAAIAAAAIQBH3dx5BAAAAAIAAAAIAAAAZGF0YS50eHTLzwYAUEsDBBQAAAAIAAAAIQDqKxPxjAAAAKcAAAANAAAAbWFuaWZlc3QuanNvbh2LzQrCMBCEX6XkLJJs06Tr2Ysv4EU85GdDK9qWdEGl9N1NZC7DzPdtYsnzgwJfzuLUiDc5HiiLQyPSnF+Or5TXcZ7Kp+o2Pmkt/baJpYDViI7dkT9cFf/l/w2lr4ODzlQCTI+tsR5kF5QJ1AJFDVKiBt+XKAIDMQUrI/qAyQdrg0aD6HRSMYn9vv8AUEsBAhQDFAAAAAgAAAAhAEfd3HkEAAAAAgAAAAgAAAAAAAAAAAAAAIABAAAAAGRhdGEudHh0UEsBAhQDFAAAAAgAAAAhAOorE/GMAAAApwAAAA0AAAAAAAAAAAAAAIABKgAAAG1hbmlmZXN0Lmpzb25QSwUGAAAAAAIAAgBxAAAA4QAAAAAA",
    "UEsDBBQAAAAIAAAAIQBH3dx5BAAAAAIAAAAIAAAAZGF0YS50eHTLzwYAUEsDBBQAAAAIAAAAIQBxRFFfigAAAKUAAAANAAAAbWFuaWZlc3QuanNvbh2LwQ7CIBBEf6XhbAxsKXQ9e/EHvBgPsEBao9LQPWia/rtg5vIyb2YTS8mPSHw5i1MnMk+xiEMnUi4vx9dY1jm/q1Gtm59xrXzbxOJ4avvg2B35w+3iv/zXUHmdHAymLcCM2BvrQQ6kDMUeYtAgJWrwY42KYCAksjKgJ0yerCWNBtHppEIS+33/AVBLAQIUAxQAAAAIAAAAIQBH3dx5BAAAAAIAAAAIAAAAAAAAAAAAAACAAQAAAABkYXRhLnR4dFBLAQIUAxQAAAAIAAAAIQBxRFFfigAAAKUAAAANAAAAAAAAAAAAAACAASoAAABtYW5pZmVzdC5qc29uUEsFBgAAAAACAAIAcQAAAN8AAAAAAA==",
    "UEsDBBQAAAAIAAAAIQBH3dx5BAAAAAIAAAALAAAALi4vZGF0YS50eHTLzwYAUEsDBBQAAAAIAAAAIQDka+F+jgAAAKoAAAANAAAAbWFuaWZlc3QuanNvbh2LOw7CMBBEr4K2RsHeOHaWmoYL0CAKf9ZKEJDIsQQoyt2x0TRPM29WmNN0Z5/PJzju4M02D5xgv4M4pafNF07LOL3KJms3PngpfF1hLmJ9NM0h2Gyb/Mn15b75b2DhZbDY6Sqh7qnVxqHovNSeW+SgUAhS6PoSyagxRG9EIOcpOm+MV6SJrIoyRNhu2w9QSwECFAMUAAAACAAAACEAR93ceQQAAAACAAAACwAAAAAAAAAAAAAAgAEAAAAALi4vZGF0YS50eHRQSwECFAMUAAAACAAAACEA5Gvhfo4AAACqAAAADQAAAAAAAAAAAAAAgAEtAAAAbWFuaWZlc3QuanNvblBLBQYAAAAAAgACAHQAAADmAAAAAAA=",
].map { Data(base64Encoded: $0)! }

@Test func standardArchive() throws {
    let policy = try StandardReport(definition: Data(template.utf8))
    #expect(try policy.inspect(zip: archives[0]) == 1)
    for invalid in archives.dropFirst() {
        #expect(throws: InspectionFailure.self) { try policy.inspect(zip: invalid) }
    }
    for length in 0..<archives[0].count {
        #expect(throws: InspectionFailure.self) { try policy.inspect(zip: archives[0].prefix(length)) }
    }
}

@Test func strictDefinition() throws {
    for fragment in [#""revision":1"#, #""provider":true"#, #""files":null"#, #""files":[]"#] {
        let invalid = template.dropLast() + "," + fragment + "}"
        #expect(throws: InspectionFailure.self) { try StandardReport(definition: Data(invalid.utf8)) }
    }
    for limit in [1, 2, 3] {
        let exact =
            template.dropLast() + #","files":[{"path":"data.txt","required":true,"maxBytes":\#(limit)}]}"#
        let policy = try StandardReport(definition: Data(exact.utf8))
        if limit == 1 {
            #expect(throws: InspectionFailure.self) { try policy.inspect(zip: archives[0]) }
        } else {
            #expect(try policy.inspect(zip: archives[0]) == 1)
        }
    }
}

@Test func localReviewAndReopen() async throws {
    let root = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let reviewer = ManualInspection(root: root)
    let folder = try await reviewer.projectsFolder()
    let json = folder.appendingPathComponent("weather.json")
    let sample = root.appendingPathComponent("sample.zip")
    try Data(template.utf8).write(to: json)
    try archives[0].write(to: sample)
    let first = try await reviewer.previewLocal()
    try Data(template.utf8).write(to: json, options: .atomic)
    do {
        try await reviewer.applyLocal(first, samples: ["weather": sample])
        Issue.record("Replaced definition accepted")
    } catch InspectionFailure.source {}
    let second = try await reviewer.previewLocal()
    try await reviewer.applyLocal(second, samples: ["weather": sample])
    let installed = try await reviewer.installedProjects()
    let record = try #require(installed.first)
    #expect(try await reviewer.importZIP(sample, for: record) == 1)
    #expect(try await reviewer.importZIP(sample, for: record) == 1)
    try archives[1].write(to: sample)
    do {
        _ = try await reviewer.importZIP(sample, for: record)
        Issue.record("Crossed manifest passed")
    } catch InspectionFailure.manifest {}
    let history = try await reviewer.history("weather")
    #expect(history.map(\.outcome) == ["blocked", "inspected"])
    try FileManager.default.removeItem(at: sample)
    let last = try #require(history.last)
    #expect(try await reviewer.reopen(last) == 1)
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["INBOX_SYNTHETIC_PAIRS"] != nil), arguments: 1...12)
func independentPairs(_ iteration: Int) async throws {
    let environment = ProcessInfo.processInfo.environment
    let base = URL(fileURLWithPath: try #require(environment["INBOX_SYNTHETIC_PAIRS"]))
    let age = try Age(
        executable: URL(fileURLWithPath: try #require(environment["INBOX_TEST_AGE"])),
        sha256: try #require(environment["INBOX_TEST_PIN"]))
    let root = base.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let reviewer = ManualInspection(root: root)
    for name in ["weather", "radio"] {
        try await reviewer.createManualProject(id: name, label: name)
        let records = try await reviewer.installedProjects()
        let record = try #require(records.first { $0.id == name })
        let receipt = base.appendingPathComponent(name + "/27dc4ace-ef1b-40b5-9ecc-78bf21060847.receipt.json")
        let key = try Data(contentsOf: base.appendingPathComponent(name + ".identity"))
        let id = try await reviewer.admitPair(
            receipt: receipt, project: record, key: "test-key", authorized: { true })
        let duplicate = try await reviewer.admitPair(
            receipt: receipt, project: record, key: "test-key", authorized: { true })
        #expect(id == duplicate)
        let items = try await reviewer.history(name)
        let item = try #require(items.first)
        #expect(item.outcome == "pending")
        do {
            _ = try await reviewer.decrypt(
                item, receipt: receipt, age: age, lookup: { throw VerificationError.missingIdentity },
                authorized: { true }, approve: { false })
            Issue.record("Cancelled inspection succeeded")
        } catch VerificationError.denied {}
        let exact = try Data(contentsOf: receipt)
        let alternate = root.appendingPathComponent(receipt.lastPathComponent)
        try (exact + Data([32])).write(to: alternate)
        do {
            _ = try await reviewer.decrypt(
                item, receipt: alternate, age: age, lookup: { key }, authorized: { true }, approve: { true })
            Issue.record("Changed receipt accepted")
        } catch VerificationError.denied {}
        do {
            _ = try await reviewer.decrypt(
                item, receipt: receipt, age: age, lookup: { key }, authorized: { false }, approve: { true })
            Issue.record("Revoked approval accepted")
        } catch VerificationError.denied {}
        let count = try await reviewer.decrypt(
            item, receipt: receipt, age: age, lookup: { key }, authorized: { true }, approve: { true })
        #expect(count == 1)
        for _ in 0..<12 {
            let repeatCount = try await reviewer.decrypt(
                item, receipt: receipt, age: age, lookup: { key }, authorized: { true }, approve: { true })
            #expect(repeatCount == 1)
        }
        #expect(try await reviewer.history(name).first?.outcome == "inspected")
    }
}

@Test func stagedChangesAndRollback() async throws {
    let root = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let reviewer = ManualInspection(root: root.appendingPathComponent("ledger"))
    let folder = root.appendingPathComponent("Weather")
    for dir in ["Branding", "Configuration"] {
        try FileManager.default.createDirectory(
            at: folder.appendingPathComponent(dir), withIntermediateDirectories: true)
    }
    let pixel = Data(
        base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg==")!
    for n in 0..<pixel.count {
        #expect(throws: InspectionFailure.self) { try StaticArtwork(png: pixel.prefix(n)) }
    }
    let icon = folder.appendingPathComponent("Branding/icon.png")
    try pixel.write(to: icon)
    let json = folder.appendingPathComponent("Configuration/weather.json")
    try Data(template.replacingOccurrences(of: #""revision":1"#, with: #""revision":2"#).utf8).write(to: json)
    try await reviewer.createManualProject(id: "weather", label: "Weather")
    let records = try await reviewer.installedProjects()
    let record = try #require(records.first)
    let first = try await reviewer.stage(record, folder: folder, configuration: true, branding: true)
    let sample = root.appendingPathComponent("sample.zip")
    try archives[0].write(to: sample)
    try pixel.write(to: icon, options: .atomic)
    do {
        try await reviewer.applyStage(first, sample: sample, authorized: { true })
        Issue.record("Stale artwork accepted")
    } catch InspectionFailure.source {}
    #expect(try await reviewer.artwork("weather") == nil)
    let local = try await reviewer.projectsFolder().appendingPathComponent("weather.json")
    try record.bytes.write(to: local)
    let current = try await reviewer.stage(record, folder: folder, configuration: true, branding: true)
    await #expect(throws: InspectionFailure.self) {
        try await reviewer.applyStage(current, sample: sample, authorized: { true })
    }
    #expect(try await reviewer.artwork("weather") == nil)
    try await reviewer.applyStage(current, sample: sample, preferFolder: true, authorized: { true })
    #expect(try await reviewer.artwork("weather")?.icon?.pixels == Data([255, 0, 0, 255]))
    let versions = try await reviewer.revisions("weather")
    #expect(versions.map(\.revision) == [2, 1])
    let old = try #require(versions.last)
    let active = try #require(versions.first)
    try FileManager.default.removeItem(at: icon)
    try pixel.write(to: folder.appendingPathComponent("Branding/logo.png"))
    let logo = try await reviewer.stage(active, folder: folder, configuration: false, branding: true)
    try await reviewer.applyStage(logo, sample: nil, authorized: { true })
    let both = try await reviewer.artwork("weather")
    #expect(both?.icon != nil && both?.logo != nil)
    let stale = try await reviewer.stage(active, folder: folder, configuration: false, branding: true)
    try await reviewer.rollback(old, sample: sample)
    await #expect(throws: (any Error).self) {
        try await reviewer.applyStage(stale, sample: nil, authorized: { true })
    }
    #expect(try await reviewer.installedProjects().first?.revision == 1)
    try await reviewer.resetArtwork("weather")
    #expect(try await reviewer.artwork("weather") == nil)
}

@Test func offlineRestoreAndPinnedRevision() async throws {
    let base = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: base, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: base) }
    let source = ManualInspection(root: base.appendingPathComponent("source"))
    let folder = try await source.projectsFolder()
    let json = folder.appendingPathComponent("weather.json")
    let zip = base.appendingPathComponent("archive.zip")
    try archives[0].write(to: zip)
    try await source.createManualProject(id: "weather", label: "Weather")
    let records = try await source.installedProjects()
    let first = try #require(records.first)
    try await source.exportDefinition(first)
    #expect(try Data(contentsOf: json) == first.bytes)
    let peer = ManualInspection(root: base.appendingPathComponent("independent"))
    let destination = try await peer.projectsFolder().appendingPathComponent("weather.json")
    try FileManager.default.copyItem(at: json, to: destination)
    let transfer = try await peer.previewLocal()
    #expect(transfer.active.isEmpty && transfer.highest.isEmpty)
    #expect(try await peer.installedProjects().isEmpty)
    try await peer.applyLocal(transfer, samples: ["weather": zip])
    #expect(try await peer.history("weather").isEmpty)
    let sourceID = try await source.installationID()
    #expect(try await peer.installationID() != sourceID)
    #expect(try await source.importZIP(zip, for: first) == 1)
    let next = template.replacingOccurrences(of: #""revision":1"#, with: #""revision":2"#)
    try Data(next.utf8).write(to: json)
    let preview = try await source.previewLocal()
    try await source.applyLocal(preview, samples: ["weather": zip])
    let updated = try await source.installedProjects()
    let active = try #require(updated.first)
    #expect(try await source.importZIP(zip, for: active) == 1)
    let backup = base.appendingPathComponent("copy")
    try await source.backup(to: backup)
    try FileManager.default.removeItem(at: zip)
    try FileManager.default.removeItem(at: folder)
    do {
        _ = try await source.previewLocal()
        Issue.record("Deleted Projects folder recreated")
    } catch InspectionFailure.source {}
    let copy = ManualInspection(root: backup)
    let originalToken = try await source.installationID()
    #expect(try await copy.installationID() != originalToken)
    #expect(try await copy.installedProjects().first?.revision == 2)
    let history = try await copy.history("weather")
    #expect(history.map(\.revision) == [1])
    let item = try #require(history.first)
    #expect(try await copy.reopen(item) == 1)
}

@Test func protectedCopiesAndUnsafeProposals() async throws {
    let root = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let reviewer = ManualInspection(root: root)
    let folder = try await reviewer.projectsFolder()
    let file = folder.appendingPathComponent("weather.json")
    try Data(template.utf8).write(to: file)
    let invalid = folder.appendingPathComponent("other.JSON")
    try Data(template.utf8).write(to: invalid)
    func refused() async throws {
        do {
            _ = try await reviewer.previewLocal()
            Issue.record("Unsafe proposal accepted")
        } catch is InspectionFailure {}
        #expect(try await reviewer.installedProjects().isEmpty)
    }
    try await refused()
    let fm = FileManager.default
    try fm.removeItem(at: invalid)
    try fm.linkItem(at: file, to: root.appendingPathComponent("alias"))
    try await refused()
    try fm.removeItem(at: root.appendingPathComponent("alias"))
    let reference = folder.appendingPathComponent("wsprrypi.json")
    try Data(template.utf8).write(to: reference)
    try await refused()
    try fm.removeItem(at: reference)
    try fm.createSymbolicLink(at: reference, withDestinationURL: file)
    try await refused()
}

@Test func strictBoundsAndCollisions() throws {
    for invalid in [
        "wsprrypi", "qrssmac", "all-projects", "needs-review", "Weather", "weather\n",
        String(repeating: "a", count: 49),
    ] {
        #expect(throws: InspectionFailure.self) {
            try StandardReport(
                definition: Data(template.replacingOccurrences(of: "weather", with: invalid).utf8))
        }
    }
    for invalid in ["0", "-1", "1.0", "1e3", "8388609", "9223372036854775808"] {
        #expect(throws: InspectionFailure.self) {
            try StandardReport(
                definition: Data(template.replacingOccurrences(of: "8388608", with: invalid).utf8))
        }
    }
    for path in [
        "A/file", "a/file/child", "a", "manifest.json", "../bad", "a/../bad", "a//file", "file.zip",
        "a/.hidden",
    ] {
        let conflict =
            template.dropLast()
            + #","files":[{"path":"a/file","required":true,"maxBytes":4},{"path":"\#(path)","required":false,"maxBytes":1}]}"#
        #expect(throws: InspectionFailure.self) { try StandardReport(definition: Data(conflict.utf8)) }
    }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["INBOX_SYNTHETIC_PAIRS"] != nil))
func atomicLocalBatch() async throws {
    let fm = FileManager.default
    let root = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    let reviewer = ManualInspection(root: root)
    let folder = try await reviewer.projectsFolder()
    let base = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["INBOX_SYNTHETIC_PAIRS"]))
    var samples = [String: URL]()
    for id in ["weather", "radio"] {
        let body = template.replacingOccurrences(of: "weather", with: id)
            .replacingOccurrences(of: "Weather", with: id.capitalized)
        try Data(body.utf8).write(to: folder.appendingPathComponent(id + ".json"))
        samples[id] = base.appendingPathComponent(id + ".zip")
    }
    let bad = folder.appendingPathComponent("third.json")
    try Data("{".utf8).write(to: bad)
    await #expect(throws: (any Error).self) { try await reviewer.previewLocal() }
    try fm.removeItem(at: bad)
    let stale = try await reviewer.previewLocal()
    let current = try await reviewer.previewLocal()
    await #expect(throws: InspectionFailure.self) { try await reviewer.applyLocal(stale, samples: samples) }
    await #expect(throws: InspectionFailure.self) { try await reviewer.applyLocal(current, samples: [:]) }
    #expect(try await reviewer.installedProjects().isEmpty)
    let ready = try await reviewer.previewLocal()
    try await reviewer.applyLocal(ready, samples: samples)
    let unchanged = try await reviewer.previewLocal()
    #expect(unchanged.changes.isEmpty)
    try await reviewer.applyLocal(unchanged, samples: [:])
    #expect(try await reviewer.installedProjects().map(\.generation) == [1, 1])
    let file = folder.appendingPathComponent("weather.json")
    try Data(template.replacingOccurrences(of: #""revision":1"#, with: #""revision":2"#).utf8).write(to: file)
    let next = try await reviewer.previewLocal()
    let radio = try #require(try await reviewer.installedProjects().first { $0.id == "radio" })
    try await reviewer.enable(radio, enabled: false)
    await #expect(throws: (any Error).self) { try await reviewer.applyLocal(next, samples: samples) }
    #expect(try await reviewer.revisions("weather").count == 1)
    try fm.removeItem(at: file)
    try fm.removeItem(at: folder.appendingPathComponent("radio.json"))
    #expect(try await reviewer.previewLocal().records.isEmpty)
    let moved = root.appendingPathComponent("moved")
    try fm.moveItem(at: folder, to: moved)
    try fm.createSymbolicLink(at: folder, withDestinationURL: moved)
    await #expect(throws: InspectionFailure.self) { try await reviewer.projectsFolder() }
    await #expect(throws: InspectionFailure.self) { try await reviewer.previewLocal() }
    try fm.removeItem(at: folder)
    try fm.moveItem(at: moved, to: folder)
    try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
    await #expect(throws: InspectionFailure.self) { try await reviewer.previewLocal() }
    try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
    #expect(try await reviewer.installedProjects().filter(\.enabled).map(\.id) == ["weather"])
}

@Test func rollbackWithRetainedProposal() async throws {
    let root = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let reviewer = ManualInspection(root: root)
    let folder = try await reviewer.projectsFolder()
    let file = folder.appendingPathComponent("weather.json")
    let sample = root.appendingPathComponent("sample.zip")
    try archives[0].write(to: sample)
    for n in [1, 3] {
        let body = template.replacingOccurrences(of: #""revision":1"#, with: "\"revision\":\(n)")
        try Data(body.utf8).write(to: file)
        let preview = try await reviewer.previewLocal()
        try await reviewer.applyLocal(preview, samples: ["weather": sample])
    }
    let versions = try await reviewer.revisions("weather")
    let old = try #require(versions.last)
    try archives[1].write(to: sample)
    let active = try #require(try await reviewer.installedProjects().first)
    await #expect(throws: InspectionFailure.self) { try await reviewer.importZIP(sample, for: active) }
    try archives[0].write(to: sample)
    try await reviewer.rollback(old, sample: sample)
    let retained = try await reviewer.previewLocal()
    #expect(retained.changes.isEmpty && retained.highest["weather"] == 3)
    try await reviewer.applyLocal(retained, samples: [:])
    let restored = try #require(try await reviewer.installedProjects().first)
    #expect(restored.revision == 1)
    try archives[1].write(to: sample)
    await #expect(throws: (any Error).self) { try await reviewer.importZIP(sample, for: restored) }
    #expect(try await reviewer.history("weather").map(\.outcome) == ["blocked"])
    try Data(template.replacingOccurrences(of: #""revision":1"#, with: #""revision":2"#).utf8).write(to: file)
    await #expect(throws: InspectionFailure.self) { try await reviewer.previewLocal() }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["INBOX_SYNTHETIC_PAIRS"] != nil))
func pairAdmissionAndRevocation() async throws {
    let env = ProcessInfo.processInfo.environment
    let base = URL(fileURLWithPath: try #require(env["INBOX_SYNTHETIC_PAIRS"]))
    let root = base.appendingPathComponent(UUID().uuidString)
    let fm = FileManager.default
    defer { try? fm.removeItem(at: root) }
    let reviewer = ManualInspection(root: root)
    try await reviewer.createManualProject(id: "weather", label: "Weather")
    let record = try #require(try await reviewer.installedProjects().first)
    let folder = root.appendingPathComponent("pair")
    try fm.copyItem(at: base.appendingPathComponent("weather"), to: folder)
    let stem = "27dc4ace-ef1b-40b5-9ecc-78bf21060847"
    let receipt = folder.appendingPathComponent(stem + ".receipt.json")
    let cipher = folder.appendingPathComponent(stem + ".zip.age")
    let original = try Data(contentsOf: cipher)
    await #expect(throws: InspectionFailure.self) {
        try await reviewer.admitPair(receipt: receipt, project: record, key: "test-key") {
            do { try original.write(to: cipher, options: .atomic) } catch { return false }
            return true
        }
    }
    #expect(try await reviewer.history("weather").isEmpty)
    let id = try await reviewer.admitPair(receipt: receipt, project: record, key: "test-key") {
        // Deterministically interleave a second arrival while the first awaits authorization.
        let other = try? await reviewer.admitPair(
            receipt: receipt, project: record, key: "test-key", authorized: { true })
        return other != nil
    }
    let cases = try await reviewer.history("weather")
    #expect(cases.map(\.id) == [id])
    let item = try #require(cases.first)
    let body = try Data(contentsOf: receipt)
    try (body + Data([32])).write(to: receipt)
    await #expect(throws: (any Error).self) {
        try await reviewer.admitPair(receipt: receipt, project: record, key: "test-key", authorized: { true })
    }
    #expect(try await reviewer.conflicts("weather").count == 1)
    let age = try Age(executable: URL(fileURLWithPath: try #require(env["INBOX_TEST_AGE"])),
                      sha256: try #require(env["INBOX_TEST_PIN"]))
    let missing = try Age(executable: root.appendingPathComponent("absent"),
                          sha256: try #require(env["INBOX_TEST_PIN"]))
    try fm.removeItem(at: receipt)
    await #expect(throws: InspectionFailure.self) {
        try await reviewer.decrypt(item, receipt: receipt, age: age,
            lookup: { Issue.record("Lookup without receipt"); return Data() },
            authorized: { true }, approve: { true })
    }
    try body.write(to: receipt)
    await #expect(throws: VerificationError.self) {
        try await reviewer.decrypt(item, receipt: receipt, age: missing,
            lookup: { Issue.record("Lookup without tool"); return Data() },
            authorized: { true }, approve: { true })
    }
    await #expect(throws: VerificationError.self) {
        try await reviewer.decrypt(item, receipt: receipt, age: age,
            lookup: { throw VerificationError.missingIdentity }, authorized: { true }, approve: { true })
    }
    #expect(try await reviewer.importZIP(base.appendingPathComponent("weather.zip"), for: record) == 1)
    await #expect(throws: (any Error).self) {
        try await reviewer.decrypt(item, receipt: receipt, age: age,
            lookup: { Issue.record("Lookup after disable"); return Data() },
            authorized: { true }, approve: {
                do {
                    try await reviewer.enable(record, enabled: false)
                    guard let disabled = try await reviewer.installedProjects().first else { return false }
                    try await reviewer.enable(disabled, enabled: true)
                    return true
                } catch { Issue.record("Could not cycle project"); return false }
            })
    }
    #expect(try await reviewer.history("weather").first { $0.id == id }?.outcome == "pending")
    let key = try Data(contentsOf: base.appendingPathComponent("weather.identity"))
    let permission = ReviewPermission()
    await #expect(throws: VerificationError.self) {
        try await reviewer.decrypt(item, receipt: receipt, age: age, lookup: { key },
                                   authorized: { await permission.authorized() }, approve: { true })
    }
    #expect(try await reviewer.history("weather").first { $0.id == id }?.outcome == "pending")
    #expect(try await reviewer.decrypt(item, receipt: receipt, age: age,
        lookup: { key }, authorized: { true }, approve: { true }) == 1)
}

@Test func concurrentZIPAndUnsafeSources() async throws {
    let fm = FileManager.default
    let root = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    let reviewer = ManualInspection(root: root)
    let folder = try await reviewer.projectsFolder()
    try await reviewer.createManualProject(id: "weather", label: "Weather")
    let record = try #require(try await reviewer.installedProjects().first)
    let file = root.appendingPathComponent("sample.zip")
    try archives[0].write(to: file)
    try await withThrowingTaskGroup(of: Int.self) { group in
        for _ in 0..<12 { group.addTask { try await reviewer.importZIP(file, for: record) } }
        for try await count in group { #expect(count == 1) }
    }
    #expect(try await reviewer.history("weather").map(\.outcome) == ["inspected"])
    let probe = folder.appendingPathComponent("weather.json")
    #expect(mkfifo(probe.path, 0o600) == 0)
    await #expect(throws: InspectionFailure.self) { try await reviewer.previewLocal() }
    try fm.removeItem(at: probe)
    try Data(repeating: 32, count: 262145).write(to: probe)
    await #expect(throws: InspectionFailure.self) { try await reviewer.previewLocal() }
    try fm.removeItem(at: probe)
    try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: folder.path)
    defer { try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
    await #expect(throws: InspectionFailure.self) { try await reviewer.projectsFolder() }
    await #expect(throws: InspectionFailure.self) { try await reviewer.previewLocal() }
    try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
    #expect(try await reviewer.previewLocal().records.isEmpty)
    for i in 0..<257 { try Data().write(to: folder.appendingPathComponent(".skip-\(i)")) }
    await #expect(throws: InspectionFailure.self) { try await reviewer.previewLocal() }
    #expect(try await reviewer.installedProjects().first?.generation == record.generation)
    #expect(try await reviewer.history("weather").count == 1)
}

private actor ReviewPermission {
    private var checks = 0
    func authorized() -> Bool {
        checks += 1
        // Revoke after the final pre-launch check, before publishing the result.
        return checks <= 4
    }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["INBOX_SYNTHETIC_PAIRS"] != nil))
func forgedFirstArrivalAndRestart() async throws {
    let env = ProcessInfo.processInfo.environment
    let base = URL(fileURLWithPath: try #require(env["INBOX_SYNTHETIC_PAIRS"]))
    let root = base.appendingPathComponent(UUID().uuidString)
    let fm = FileManager.default
    defer { try? fm.removeItem(at: root) }
    let source = base.appendingPathComponent("weather")
    let forged = root.appendingPathComponent("forged")
    let stem = "27dc4ace-ef1b-40b5-9ecc-78bf21060847"
    let receipt = forged.appendingPathComponent(stem + ".receipt.json")
    let genuine = source.appendingPathComponent(receipt.lastPathComponent)
    let key = try Data(contentsOf: base.appendingPathComponent("weather.identity"))
    let age = try Age(executable: URL(fileURLWithPath: try #require(env["INBOX_TEST_AGE"])),
                      sha256: try #require(env["INBOX_TEST_PIN"]))
    let store = root.appendingPathComponent("store")
    try fm.createDirectory(at: root, withIntermediateDirectories: false)
    try fm.copyItem(at: source, to: forged)
    let cipher = forged.appendingPathComponent(stem + ".zip.age")
    var bytes = try Data(contentsOf: cipher)
    bytes[bytes.count - 1] ^= 1
    try bytes.write(to: cipher)
    var fields = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: genuine)) as? [String: Any])
    fields["ciphertextSHA256"] = SHA256.hash(data: bytes).hex
    try JSONSerialization.data(withJSONObject: fields).write(to: receipt)
    func submit() async throws -> Int64 {
        let reviewer = ManualInspection(root: store)
        try await reviewer.createManualProject(id: "weather", label: "Weather")
        let record = try #require(try await reviewer.installedProjects().first)
        let id = try await reviewer.admitPair(receipt: receipt, project: record, key: "test-key",
                                               authorized: { true })
        await #expect(throws: (any Error).self) {
            try await reviewer.admitPair(receipt: genuine, project: record, key: "test-key", authorized: { true })
        }
        let item = try #require(try await reviewer.history("weather").first)
        await #expect(throws: VerificationError.self) {
            try await reviewer.decrypt(item, receipt: receipt, age: age, lookup: { key },
                                       authorized: { true }, approve: { true })
        }
        return id
    }
    let id = try await submit()
    let reopened = ManualInspection(root: store)
    let cases = try await reopened.history("weather")
    #expect(cases.map(\.id) == [id])
    #expect(cases.map(\.outcome) == ["blocked"])
    #expect(try await reopened.conflicts("weather").count == 1)
    let record = try #require(try await reopened.installedProjects().first)
    await #expect(throws: (any Error).self) {
        try await reopened.admitPair(receipt: genuine, project: record, key: "test-key", authorized: { true })
    }
    #expect(try await reopened.history("weather").map(\.outcome) == ["blocked"])
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["INBOX_TEST_KEYGEN"] != nil))
func interruptedEnrollmentBeforeKeychain() async throws {
    let env = ProcessInfo.processInfo.environment
    let base = URL(fileURLWithPath: try #require(env["INBOX_SYNTHETIC_PAIRS"]))
    let tool = URL(fileURLWithPath: try #require(env["INBOX_TEST_KEYGEN"]))
    let pin = try #require(env["INBOX_TEST_KEYGEN_PIN"])
    let root = base.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let reviewer = ManualInspection(root: root)
    try await reviewer.createManualProject(id: "weather", label: "Weather")
    let file = base.appendingPathComponent("weather.identity")
    struct Stop: Error { let key: ProjectKey }
    for name in ["radio", "weather", "weather"] {
        let publicKey = try String(contentsOf: base.appendingPathComponent(name + ".recipient"), encoding: .utf8)
        do {
            _ = try await ProjectKey.enroll(
                project: "weather", label: "test-key", recipient: publicKey.trimmingCharacters(in: .whitespacesAndNewlines),
                file: file, keygen: tool, pin: pin
            ) { key in
                try await reviewer.prepareKey(key)
                // Stop unconditionally before SecItemAdd. No interactive account is touched.
                throw Stop(key: key)
            }
            Issue.record("Enrollment ignored preparation failure")
        } catch let stop as Stop {
            #expect(name == "weather")
            try await reviewer.finishKey(stop.key)
        } catch VerificationError.unapprovedKey {
            #expect(name == "radio")
        }
    }
    #expect(try await reviewer.history("weather").isEmpty)
}

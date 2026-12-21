import Foundation
import IntakePersistence
import IntakeSecurity
import Testing
@testable import DropboxIntegration

private func directory() throws -> URL {
    let root = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    return root
}

@Test func localLifecycle() async throws {
    let root = try directory()
    defer { try? FileManager.default.removeItem(at: root) }
    let files = root.appendingPathComponent("Submissions")
    let fm = FileManager.default
    try fm.createDirectory(at: files, withIntermediateDirectories: false)
    let reader = try BetaReader(root: root)
    let folder = try SyncFolder(files, namespace: reader.namespace)
    let stem = "414-" + UUID().uuidString.lowercased()
    let receipt = files.appendingPathComponent(stem + ".receipt.json")
    let archive = files.appendingPathComponent(stem + ".tar.gz.age")
    let data = Data("original".utf8)
    try data.write(to: receipt)
    #expect(try await reader.check(folder).1.isEmpty)
    try data.write(to: archive)
    let initial = try await reader.check(folder)
    let item = try #require(initial.1.first)
    let snapshot = try await reader.snapshot(item)
    #expect(snapshot.cipher == data && snapshot.receipt == data)
    let report = try await reader.maintenance()
    let link = try report.link(for: item.id)
    try await reader.archive(item, report: report)
    #expect(try await reader.check(folder).1.first?.id == item.id)
    let saved = try await reader.maintenance()
    #expect(saved.rows.first { $0.id == item.id }?.inArchive == true)
    await #expect(throws: (any Error).self) { try await reader.restore(item, report: report) }
    await #expect(throws: (any Error).self) { try await reader.deleteSaved(item.id, report: saved) }
    try await reader.restore(item, report: saved)
    let restored = try await reader.maintenance()
    #expect(restored.rows.first { $0.id == item.id }?.inArchive == false)
    #expect(try await reader.archived(item).cipher == data)
    await #expect(throws: (any Error).self) { try await reader.restore(item, report: restored) }
    try Data("replaced".utf8).write(to: archive, options: .atomic)
    await #expect(throws: (any Error).self) { try await reader.archive(item, report: restored) }
    await #expect(throws: (any Error).self) { try await reader.snapshot(item) }
    let replaced = try await reader.check(folder)
    #expect(replaced.1.count == 1 && replaced.1.first?.id != item.id)
    await #expect(throws: (any Error).self) { try await reader.deleteSaved(item.id, report: saved) }
    let afterReplacement = try await reader.maintenance()
    #expect(afterReplacement.rows.first { $0.id == item.id }?.inArchive == true)
    await #expect(throws: (any Error).self) { try await reader.restore(item, report: afterReplacement) }
    try fm.removeItem(at: receipt)
    #expect(try await reader.check(folder).1.isEmpty)
    #expect(try await reader.maintenance().resolve(link) == item.id)
    #expect(try await reader.archived(item).cipher == data)
    try fm.createSymbolicLink(at: receipt, withDestinationURL: archive)
    #expect(try await reader.check(folder).1.isEmpty)
    #expect(await reader.skipped == 1)
    try fm.removeItem(at: receipt)
    try fm.linkItem(at: archive, to: receipt)
    #expect(try await reader.check(folder).1.isEmpty)
    try fm.moveItem(at: files, to: root.appendingPathComponent("old"))
    try fm.createDirectory(at: files, withIntermediateDirectories: false)
    await #expect(throws: (any Error).self) { try await reader.check(folder) }
}

@Test func localMigrationAndBurst() async throws {
    let root = try directory()
    defer { try? FileManager.default.removeItem(at: root) }
    let folderURL = root.appendingPathComponent("Incoming")
    try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: false)
    let mock = try Mock()
    let binding = mock.binding
    let folder = try SyncFolder(folderURL, namespace: binding.namespace)
    func write(_ stem: String) throws -> [Entry] {
        try [".receipt.json", ".tar.gz.age"].map { suffix in
            let path = "/Incoming/" + stem + suffix
            let bytes = SampleProvider.bytes(path)
            try bytes.write(to: folderURL.appendingPathComponent(stem + suffix))
            return Entry(tag: "file", path: path, id: "id:" + UUID().uuidString, revision: "1",
                         hash: Fingerprint.calculate(bytes).dropbox, size: bytes.count)
        }
    }
    func seed() async throws -> DirectCandidate {
        let store = try Coordinator(root: root.appendingPathComponent("Support Inbox Beta " + binding.namespace))
        let source = Discovery(provider: mock, store: store)
        await mock.add(try write("22-" + UUID().uuidString.lowercased()), "old")
        _ = await source.sync(.wsprrypi)
        return try #require(try await source.candidates().first)
    }
    let item = try await seed()
    for _ in 0..<8 { _ = try write("anonymous-" + UUID().uuidString.lowercased()) }
    let reader = try BetaReader(root: root, app: binding.client, account: binding.account, incoming: binding.folderID)
    let result = try await reader.check(folder)
    #expect(result.1.count == 9 && result.1.contains { $0.id == item.id })
    #expect(try await reader.knownInvitations().isEmpty)
    let other = try SyncFolder(folderURL, namespace: "other")
    await #expect(throws: SyncError.folderIdentity) { try await reader.check(other) }
}

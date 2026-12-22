import Foundation
import Testing

@testable import DropboxIntegration

@Test func immediateChildrenOnly() throws {
    let fm = FileManager.default
    let base = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: base) }
    let parent = base.appendingPathComponent("Support Inbox")
    let vault = base.appendingPathComponent("Private")
    let legacy = parent.appendingPathComponent("Legacy/Pi")
    try fm.createDirectory(at: legacy, withIntermediateDirectories: true)
    let root = try SyncFolder(parent, namespace: "test")
    func children() throws -> [SyncFolder] { try root.projectFolders(privateRoot: vault, legacy: legacy) }
    #expect(try children().isEmpty)
    for name in ["Weather/Configuration", "Radio/Branding", ".hidden"] {
        try fm.createDirectory(at: parent.appendingPathComponent(name), withIntermediateDirectories: true)
    }
    try fm.createSymbolicLink(at: parent.appendingPathComponent("redirect"), withDestinationURL: legacy)
    let found = try children()
    #expect(found.map { $0.location.lastPathComponent } == ["Radio", "Weather"])
    let old = try #require(found.first)
    try fm.moveItem(at: old.location, to: parent.appendingPathComponent("Renamed"))
    try fm.createDirectory(at: old.location, withIntermediateDirectories: false)
    #expect(!old.accessible)
    #expect(throws: (any Error).self) { try root.projectFolders(privateRoot: legacy, legacy: nil) }
    #expect(throws: (any Error).self) { try root.projectFolders(privateRoot: vault, legacy: parent) }
}

@Test func reservedFoldersAndSubstitution() throws {
    let fm = FileManager.default
    let base = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: base) }
    let parent = base.appendingPathComponent("Support Inbox")
    let project = parent.appendingPathComponent("Weather")
    let filename = UUID().uuidString.lowercased() + ".receipt.json"
    for name in ["Configuration", "Branding"] {
        let folder = project.appendingPathComponent(name)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("ignored".utf8).write(to: folder.appendingPathComponent(filename))
    }
    let original = try SyncFolder(project, namespace: "test")
    #expect(try original.standardReceipts().isEmpty)
    try Data("root".utf8).write(to: project.appendingPathComponent(filename))
    #expect(try original.standardReceipts().map(\.lastPathComponent) == [filename])
    try fm.moveItem(at: parent, to: base.appendingPathComponent("old"))
    try fm.createDirectory(at: project, withIntermediateDirectories: true)
    #expect(throws: (any Error).self) { try original.standardReceipts() }
}

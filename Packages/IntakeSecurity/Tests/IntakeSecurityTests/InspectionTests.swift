import Foundation
import IntakePersistence
import Testing
@testable import IntakeSecurity

@Test func memberNamespaces() throws {
    let outside = ["/etc/example", "bundle/../escape", "bundle//item", "bundle/a\\b", "bundle/./item",
                   "bundle/x:y", "bundle/a\u{0}b", "bundle/a\u{202e}txt", "bundle/" + String(repeating: "a", count: 256)]
    for path in outside {
        #expect(throws: InspectionFailure.unsafe) { try ArchiveReader.parts(path) }
    }
    for (a, b) in [("a", "a"), ("a", "A"), ("a", "a/b"), ("a/b", "a"), ("D/a", "d/b"),
                   ("caf\u{e9}/a", "cafe\u{301}/b"), ("A/B.txt", "A/b.TXT")] {
        var reader = ArchiveReader(pi: true)
        try reader.add("bundle/" + a, directory: false, contents: Data(), pi: true)
        #expect(throws: InspectionFailure.unsafe) {
            try reader.add("bundle/" + b, directory: false, contents: Data(), pi: true)
        }
    }
}

@Test func memberLimitsAndPreview() throws {
    var reader = ArchiveReader(pi: true)
    let text = Data(("a\u{1b}b\u{202e}" + String(repeating: "x", count: 17000)).utf8)
    try reader.add("bundle/notes.txt", directory: false, contents: text, pi: true)
    let result = try #require(reader.files["notes.txt"]?.preview)
    #expect(result.hasPrefix("abx") && result.utf8.count <= 16384)
    for i in 1..<2048 {
        try reader.add("bundle/file\(i)", directory: false, contents: Data(), pi: true)
    }
    #expect(throws: InspectionFailure.limit) {
        try reader.add("bundle/excess", directory: false, contents: Data(), pi: true)
    }
    var directories = ArchiveReader(pi: false)
    for i in 0..<4096 {
        try directories.add("parent/dir\(i)", directory: true, contents: Data(), pi: false)
    }
    #expect(throws: InspectionFailure.limit) {
        try directories.add("parent/excess", directory: true, contents: Data(), pi: false)
    }
}

@Test func truncatedHeaders() throws {
    for n in 0...512 {
        let bytes = Data(repeating: 0, count: n)
        var reader = ArchiveReader(pi: false)
        #expect(throws: InspectionFailure.unsafe) { try reader.zip(bytes) }
        #expect(throws: InspectionFailure.unsafe) { try reader.tar(bytes) }
    }
}

@Test func interruptedInspection() async throws {
    let task = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        _ = try await Inspector.shared.inspect(Data(), project: .qrssmac, receipt: nil, origin: .legacy, duplicate: false)
    }
    await #expect(throws: CancellationError.self) { try await task.value }
}

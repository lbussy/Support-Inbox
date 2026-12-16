import Foundation
import Testing
@testable import IntakeSecurity

// Generated independently with Python hashlib, repeating bytes 0...250.
@Test func knownAnswers() throws {
    let vectors = [
        (0, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
         "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
        (1, "6e340b9cffb37a989ca544e6bb780a2c78901d3fb33738768511a30617afa01d",
         "1406e05881e299367766d313e26c05564ec91bf721d31726bd6e46e60689539a"),
        (4194303, "8bc25f24c0f447466930cda6b0ac7405adc7f6348c50204caa9f9a5b6217ed42",
         "e1d05b9adf4293b7fec11b099ce74116fc06dfa733a9833be9166ab4c769da43"),
        (4194304, "a117210941a0b00dcb2d8577e680d84b6fa0eaf760d2afc654c953b9859d54fa",
         "b9654428408015906b44a00935b70af33830aa344b780b0eabd535a133150d04"),
        (4194305, "f4711f6bc42a8dc6520e30e306743855a82c7bdecd6e7d3edfb04b6f4524f7bd",
         "4a6cc0a344febaa07772e7c974834b2fb1d24594d4ba15f27c97a54699709f44"),
        (8388608, "bdf23837181f5808331800c1ae2b4f7d7a839536b10d58491471c50dde23833a",
         "b76a633d9733b991a976dba723df6940bfaf789390a929fe8f68fd1b4705c8c1"),
        (8388707, "e84440747c16ca45cfdad022a820eed7ddad68a8442fb10a34420e3961c9d940",
         "b8a8506c886a36cec63646be776162e9e8059e7835de7d81b6fc897ec94ceb0e"),
        (26214400, "a1df3c56c879f59b19bb679784bb1227add4042f41afddcf6979c14f4886b7a6",
         "4b8600351a4aed9ce4d7288efbe99803d4755f6fd30f3318bfc13c7b33fe7b52"),
        (52428800, "3a7aef326b898081e6fb7b9599db2618b4f5e5301b64078f0f4e1f5382f634b9",
         "707f9d05718754c80adc3e3084f14afb4c555696231ab80d9f443b5b636b706b")
    ]
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    let pattern = Data((0..<65511).map { UInt8($0 % 251) })
    for (size, ordinary, provider) in vectors {
        var bytes = Data()
        while bytes.count < size { bytes.append(pattern.prefix(min(pattern.count, size - bytes.count))) }
        try bytes.write(to: url)
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let result = try Fingerprint.read(file, limit: size)
        #expect(result.size == size)
        #expect(result.sha256 == ordinary)
        #expect(result.dropbox == provider)
        if size > 0 {
            #expect(throws: VerificationError.limit) { try Fingerprint.read(file, limit: size - 1) }
        }
    }
}

@Test func betaIdentityFileRestrictions() throws {
    let identity = BetaPiIdentity()
    #expect(throws: VerificationError.unapprovedKey) {
        try identity.lookup(project: .qrssmac, key: "wsprrypi-bundle-2026-01")
    }
    #expect(throws: VerificationError.unapprovedKey) {
        try identity.lookup(project: .wsprrypi, key: "other")
    }
    let fm = FileManager.default
    let root = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? fm.removeItem(at: root) }
    let file = root.appendingPathComponent("fixture")
    let link = root.appendingPathComponent("link")
    func read(_ url: URL) throws -> Data { try BetaPiIdentity.readIdentity(at: url) }
    func permissions(_ mode: Int) throws {
        try fm.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path)
    }
    try Data("# synthetic\nfixture\n".utf8).write(to: file)
    try permissions(0o600)
    #expect(throws: VerificationError.missingIdentity) { try read(file) }
    try permissions(0o400)
    #expect(try read(file) == Data("fixture".utf8))
    try fm.createSymbolicLink(at: link, withDestinationURL: root)
    #expect(throws: VerificationError.missingIdentity) { try read(link.appendingPathComponent("fixture")) }
    try fm.removeItem(at: link)
    try fm.createSymbolicLink(at: link, withDestinationURL: file)
    #expect(throws: VerificationError.missingIdentity) { try read(link) }
    try fm.removeItem(at: link)
    try fm.linkItem(at: file, to: link)
    #expect(throws: VerificationError.missingIdentity) { try read(file) }
    try fm.removeItem(at: link)
    for bytes in [Data(), Data("one\ntwo\n".utf8), Data(repeating: 65, count: 4097)] {
        try permissions(0o600)
        try bytes.write(to: file)
        try permissions(0o400)
        #expect(throws: VerificationError.missingIdentity) { try read(file) }
    }
}

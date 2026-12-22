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
        (65536, "4b640d85ab3ba30fd02c9fc9db4a8928f416322ad27022ea58a65aaee68a4df2",
         "90df369a7383e1c6da72aa68c8f7fb6ab1ba311fad0f8bae602fee725c9f6596"),
        (131072, "feb1e4409d009e0ec502eaabe321f86b5197a881e9b765252ec8a75d6957596d",
         "e8a4b6a30ace5b06c86d9dbc26a3d2778d11ef7c009fbf47c86a34e3bd8917c5"),
        (262144, "31a1f9dea0169551092d05e8bf4a446228c8c3eb4c9b713c66adcb7fd53c89be",
         "74863531772e77535008e2e4106658679b5e6b5be0cf8df74e62247723b2eaf5"),
        (524288, "61d1d9c5745bdaa4fab39240651bc242a5186b15393fd475082fcf6e84f400ab",
         "1d028782c4794e32eb5b4905158ca2500249f5cb10a7be5b7b79e964a3dff084"),
        (1048576, "631b84027d6b9e52b539c4e8373622d23032dfadc64d60af87339c9037e4f769",
         "004fbf44b4c0a58632164fc9ec00e8f35e330037fd4425dd947cf65d930762c2"),
        (4194303, "8bc25f24c0f447466930cda6b0ac7405adc7f6348c50204caa9f9a5b6217ed42",
         "e1d05b9adf4293b7fec11b099ce74116fc06dfa733a9833be9166ab4c769da43"),
        (4194304, "a117210941a0b00dcb2d8577e680d84b6fa0eaf760d2afc654c953b9859d54fa",
         "b9654428408015906b44a00935b70af33830aa344b780b0eabd535a133150d04"),
        (4194305, "f4711f6bc42a8dc6520e30e306743855a82c7bdecd6e7d3edfb04b6f4524f7bd",
         "4a6cc0a344febaa07772e7c974834b2fb1d24594d4ba15f27c97a54699709f44"),
        (5242880, "16b632f11cf950dda67dc4c184a3f9e0aa1ffa4c18927bb8977e7da97ca25bca",
         "b109747a45702e22475f0ae8a9056c7621fac74aad54f7bf80bdc6bb157d897f"),
        (8388608, "bdf23837181f5808331800c1ae2b4f7d7a839536b10d58491471c50dde23833a",
         "b76a633d9733b991a976dba723df6940bfaf789390a929fe8f68fd1b4705c8c1"),
        (8388707, "e84440747c16ca45cfdad022a820eed7ddad68a8442fb10a34420e3961c9d940",
         "b8a8506c886a36cec63646be776162e9e8059e7835de7d81b6fc897ec94ceb0e"),
        (10485760, "44f9296993796e201208c6c245b9515d36b62c87d0be4459ff347bfa054cd527",
         "9b168152f37a1b2c33d9b26ca4a679d5f99f84f8c070fd3a4491d52cbfe96af4"),
        (26214399, "2e940f67ccb5a287e586022597b8e84cda2dae8c198e407ae8630284963236a9",
         "44eea16a748fcec4b92ce7350419e0b17891c5e2cb73e806041a537f665c0aa0"),
        (26214400, "a1df3c56c879f59b19bb679784bb1227add4042f41afddcf6979c14f4886b7a6",
         "4b8600351a4aed9ce4d7288efbe99803d4755f6fd30f3318bfc13c7b33fe7b52"),
        (26214401, "ce3e067a54eb1c1b6426f1a51c98ae7085590e20d40a3f631b0182addbc6ea82",
         "6b19e70bcf43d469f769c0d4906446fdcc44b2a2c4d7ea1dc875e3791c1f079d"),
        (52428799, "87505c3219cc346fb467501ffe66aa2914f7754f0267a72afdebc9b6259257a6",
         "5a540f2d183ee94ff733c06bfcb8493cd078fd30ec604c0e33c8e2a66e1bdf06"),
        (52428800, "3a7aef326b898081e6fb7b9599db2618b4f5e5301b64078f0f4e1f5382f634b9",
         "707f9d05718754c80adc3e3084f14afb4c555696231ab80d9f443b5b636b706b"),
        (52428801, "8b00f6541d7ad44eb62e003a3baa609db004f3a2e24e0d0d15daa842a95fa68e",
         "7a3092d3e2ef4b406f5b749ac8a47e58e2c7328014268d9a32098dba35d099b0")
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

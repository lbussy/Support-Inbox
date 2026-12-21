import Foundation
import IntakePersistence

private struct Source: Identities {
    let project: Project
    let id: String
    let value: Data
    let revoke: @Sendable () -> Void

    func lookup(project: Project, key: String) throws -> Data {
        guard self.project == project, key == id else { throw VerificationError.missingIdentity }
        revoke()
        return value
    }
}

private final class Trust: Authority, @unchecked Sendable {
    private let lock = NSLock()
    private var record: Commitment?

    init(record: Commitment?) { self.record = record }
    func revoke() { lock.withLock { record = nil } }
    func current(_ item: Declaration) -> Commitment? { lock.withLock { record } }
}

private enum Failure: Error { case expectation }

private func require(_ value: Bool) throws {
    guard value else { throw Failure.expectation }
}

private let root = URL(fileURLWithPath: "runs/crypto", isDirectory: true)
private func load(_ name: String) throws -> Data { try Data(contentsOf: root.appendingPathComponent(name)) }
private func string(_ name: String) throws -> String { String(decoding: try load(name), as: UTF8.self) }

@main
struct Probe {
    static func main() async {
        do { try await run() }
        catch {
            print("Verification probe failed")
            exit(1)
        }
    }

    private static func run() async throws {
        var count = 0
        for project in Project.allCases {
            let folder = root.appendingPathComponent(project.rawValue)
            for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
                let parsed = try? Receipt(Data(contentsOf: file), project: project)
                try require((parsed != nil) == file.lastPathComponent.hasPrefix("pass-"))
                count += 1
            }
        }
        for name in try FileManager.default.contentsOfDirectory(atPath: root.path)
            where name.hasPrefix("pi-") || name.hasPrefix("qr-") {
            _ = try Receipt(load(name), project: name.hasPrefix("pi-") ? .wsprrypi : .qrssmac)
            count += 1
        }
        try await ArchiveProbe.run(root: root)
        let historical = try Receipt(load("historical/receipt"), project: .wsprrypi)
        let binary = root.appendingPathComponent(historical.filename)
        let receipt = root.appendingPathComponent(historical.filename + ".receipt.json")
        try FileManager.default.copyItem(at: root.appendingPathComponent("historical/bundle"), to: binary)
        try load("historical/receipt").write(to: receipt, options: .withoutOverwriting)
        let reviewer = ManualInspection(root: root.appendingPathComponent("historical-store"))
        let identity = Source(project: .wsprrypi, id: historical.key, value: try load("pi/key"), revoke: {})
        let tool = try Age(executable: URL(fileURLWithPath: string("tool")), sha256: string("pin"))
        let imported = try await reviewer.encrypted(binary, receipt: receipt, wsprrypi: true,
                                                     approvedKeys: [historical.key], age: tool, identities: identity) { _, _ in true }
        try require(imported.checks == .encrypted)
        try require(imported.origin == .localPair && imported.entries.count == 2)
        print("Historical 27 MiB WsprryPi import passed")
        print("Swift differential receipt checks passed (\(count))")
        for project in Project.allCases {
            for variant in Variant.allCases {
                do { try await exercise(project, variant) }
                catch {
                    print("Failed verification case \(project.rawValue) / \(variant)")
                    throw error
                }
            }
            print("\(project.rawValue) verification scenarios passed (\(Variant.allCases.count))")
        }
    }

    enum Variant: CaseIterable {
        case caseAlias, filenameAlias, hostile
        case revokedDuringApproval, revokedDuringLookup, noSpace, crossProject, keyMismatch, invalidHeader, rotated, cancelled
        case valid, unknownKey, noTrust, wrongNamespace, staleRevision, wrongRole, denied, wrongIdentity
        case altered, replacedPair, receiptWhitespace, badProvider, badReceiptProvider, missing, wrongPin
        case corruptTag, truncated, overrun, short, archiveHash, timeout, superseded, substitutedFile
    }

    static func exercise(_ project: Project, _ variant: Variant) async throws {
        let folder = project == .wsprrypi ? "pi/" : "qr/"
        var cipher = try load(folder + (variant == .hostile ? "hostile" : "bundle"))
        var raw = try load(folder + (variant == .hostile ? "hostile-receipt" : "receipt"))
        let expected = try string(folder + "expected").components(separatedBy: "\n")
        if variant == .caseAlias || variant == .filenameAlias {
            // Use a deterministic case containing K even for the randomized WsprryPi fixture.
            let prior = try Receipt(raw, project: project)
            let fixed = "ABCD-EFGH-JKMN"
            var fields = try JSONSerialization.jsonObject(with: raw) as! [String: Any]
            fields["case_id"] = fixed
            fields["encrypted_filename"] = prior.filename.replacingOccurrences(of: prior.caseID, with: fixed)
            raw = try JSONSerialization.data(withJSONObject: fields)
        }
        let original = try Receipt(raw, project: project)
        switch variant {
        case .receiptWhitespace:
            raw[raw.count - 1] = 32
        case .altered:
            cipher[cipher.count - 1] ^= 1
        case .corruptTag, .truncated, .replacedPair, .overrun, .short, .archiveHash, .invalidHeader, .rotated:
            var fields = try JSONSerialization.jsonObject(with: raw) as! [String: Any]
            switch variant {
            case .corruptTag, .replacedPair: cipher[cipher.count - 1] ^= 1
            case .truncated: cipher.removeLast()
            case .invalidHeader: cipher[0] ^= 1
            case .rotated: fields["bundle_encryption_key_id"] = project.rawValue + "-bundle-2026-02"
            case .overrun: fields["archive_size"] = original.archiveSize - 1
            case .short: fields["archive_size"] = original.archiveSize + 1
            case .archiveHash: fields["archive_sha256"] = String(repeating: "0", count: 64)
            default: break
            }
            fields["encrypted_size"] = cipher.count
            fields["encrypted_sha256"] = Fingerprint.calculate(cipher).sha256
            raw = try JSONSerialization.data(withJSONObject: fields)
            if variant == .replacedPair {
                try require(raw.count <= expectedSize(folder))
                raw.append(Data(repeating: 32, count: try expectedSize(folder) - raw.count))
            }
        default: break
        }
        let base = root.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: base) }
        let limits = variant == .noSpace ? Limits(bytes: Int64(cipher.count)) : Limits()
        let store = try Coordinator(root: base, limits: limits)
        let digits = original.artifact
        let groups = [8, 4, 4, 4, 12]
        var start = digits.startIndex
        let formatted = groups.map { width in
            let end = digits.index(start, offsetBy: width)
            defer { start = end }
            return String(digits[start..<end])
        }.joined(separator: "-")
        guard let artifact = UUID(uuidString: formatted) else { throw Failure.expectation }
        let hex = artifact.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let item = Declaration(project: project, identity: UUID(), revision: 1, artifact: artifact, bytes: Int64(cipher.count))
        let id = try await store.admit(item)
        try await store.finish(store.claim(id), data: cipher)

        let receipt = Fingerprint.calculate(raw), file = Fingerprint.calculate(cipher)
        if variant == .valid {
            try require([receipt.sha256, receipt.dropbox, file.sha256, file.dropbox] == expected)
        }
        let a = ProviderObject(.receipt, namespace: "test", path: "/r", id: "1", revision: "a",
                               contentHash: variant == .badReceiptProvider ? expected[3] : receipt.dropbox, size: raw.count)
        let b = ProviderObject(.ciphertext, namespace: "test", path: "/c", id: "2", revision: "b",
                               contentHash: variant == .badProvider ? expected[1] : file.dropbox, size: cipher.count)
        let observed = ProviderObject(variant == .wrongRole ? .receipt : .ciphertext,
                                      namespace: variant == .wrongNamespace ? "other" : "test", path: "/c", id: "2",
                                      revision: variant == .staleRevision ? "c" : "b", contentHash: b.contentHash, size: b.size)
        let stale = variant == .receiptWhitespace || variant == .replacedPair
        let alternate = project.rawValue + "-bundle-2026-02"
        let selected = variant == .rotated || variant == .keyMismatch ? alternate : original.key
        let other: Project = project == .wsprrypi ? .qrssmac : .wsprrypi
        func alias(_ value: String) -> String { value.replacingOccurrences(of: "K", with: "\u{212A}") }
        let caseID = variant == .caseAlias ? alias(original.caseID) : original.caseID
        let filename = variant == .filenameAlias ? alias(original.filename) : original.filename
        let record = Commitment(project: variant == .crossProject ? other : project, submission: item.identity, revision: 1,
                                caseID: caseID, artifact: hex, key: selected,
                                filename: filename, receiptHash: stale ? expected[0] : receipt.sha256,
                                ciphertextHash: stale || variant == .altered ? expected[2] : file.sha256,
                                receipt: a, ciphertext: b)
        let trust = Trust(record: variant == .noTrust ? nil : record)
        let service = Verifier(coordinator: store, authority: trust,
                               approved: [project: variant == .unknownKey ? [] : [original.key, alternate]])
        let pair = try Evidence(item: item, raw: raw, receipt: a, ciphertext: observed)
        let wrong = project == .wsprrypi ? "qr/key" : "pi/key"
        let source = Source(project: project, id: selected,
                            value: variant == .missing ? Data() : try load(variant == .wrongIdentity ? wrong : folder + "key")) {
            if variant == .revokedDuringLookup { trust.revoke() }
        }
        let age = try Age(executable: URL(fileURLWithPath: string("tool")),
                          sha256: variant == .wrongPin ? expected[0] : string("pin"),
                          timeout: variant == .timeout ? .nanoseconds(1) : .seconds(30))
        if variant == .valid {
            let manual = ManualInspection(root: root.appendingPathComponent(UUID().uuidString))
            let url = root.appendingPathComponent(original.filename)
            try cipher.write(to: url, options: .withoutOverwriting)
            var names = [original.filename + ".receipt.json"]
            if project == .wsprrypi { names.append(String(original.filename.dropLast(11)) + ".receipt.json") }
            for (i, name) in names.enumerated() {
                let path = root.appendingPathComponent(name)
                try raw.write(to: path, options: .withoutOverwriting)
                let result = try await manual.encrypted(url, receipt: path, wsprrypi: project == .wsprrypi,
                                                        approvedKeys: [selected], age: age, identities: source) {
                    $0 == original.caseID && $1 == selected
                }
                try require(result.origin == .localPair && result.checks == .encrypted && result.duplicate == (i > 0))
            }
            if project == .wsprrypi {
                // Reopen the exact retained bytes from an isolated backup after both live admissions go stale.
                let local = try Coordinator(root: root.appendingPathComponent(UUID().uuidString))
                let archiveID = UUID()
                let parts = [raw, cipher]
                let handles = parts.map { Declaration(project: project, identity: UUID(), revision: 1,
                                                     artifact: archiveID, bytes: Int64($0.count)) }
                for (handle, bytes) in zip(handles, parts) {
                    let lease = try await local.claim(local.admit(handle))
                    try await local.finish(lease, data: bytes)
                }
                try await local.saveMaintenance(project, generation: 0, change: MaintenanceChange(Data(), Data([1])),
                                                retaining: handles, hashes: parts.map { Fingerprint.calculate($0).sha256 })
                try await local.recordDropboxPage(project, after: 0, inventory: Data([1]), rebuilding: false, stale: handles)
                let destination = root.appendingPathComponent(UUID().uuidString)
                try await local.backup(to: destination)
                let restored = try Coordinator(root: destination)
                var recovered = [Data]()
                for handle in handles {
                    let file = try await restored.openRetained(handle)
                    defer { try? file.close() }
                    recovered.append(try file.readToEnd() ?? Data())
                }
                try require(recovered == parts)
                let raw = recovered[0], cipher = recovered[1]
                // A completed manual review must never authorize decryption on a new delivery.
                do {
                    _ = try await manual.direct(cipher, receipt: raw, issue: "123", approvedKeys: [selected],
                                                age: age, identities: source) { _, _ in false }
                    throw Failure.expectation
                } catch VerificationError.denied {}
                for issue in ["124", "123"] {
                    do {
                        let result = try await manual.direct(cipher, receipt: raw, issue: issue,
                            approvedKeys: [selected], age: age, identities: source) { id, key in
                                id == original.caseID && key == selected
                            }
                        try require(issue == "123" && result.origin == .dropbox && result.checks == .encrypted && result.duplicate)
                        try require(result.directBinding == Fingerprint.calculate(cipher).sha256 + Fingerprint.calculate(raw).sha256)
                    } catch VerificationError.binding {
                        try require(issue == "124")
                    }
                }
            }
        }
        var verified = false
        do {
            let check = try await service.verify(pair)
            verified = true
            if variant == .superseded {
                _ = try await store.admit(Declaration(project: project, identity: item.identity, revision: 2,
                                                       artifact: artifact, bytes: item.bytes))
            }
            if variant == .substitutedFile {
                let files = try FileManager.default.contentsOfDirectory(at: base.appendingPathComponent("Incoming"),
                                                                        includingPropertiesForKeys: nil)
                cipher[0] ^= 1
                let writer = try FileHandle(forWritingTo: files[0])
                try writer.write(contentsOf: cipher)
                try writer.close()
            }
            if variant == .cancelled {
                let task = Task {
                    try await service.decrypt(check, using: age, identities: source) { _ in
                        withUnsafeCurrentTask { $0?.cancel() }
                        return true
                    }
                }
                _ = try await task.value
                throw Failure.expectation
            }
            let result = try await service.decrypt(check, using: age, identities: source, inspect: true) {
                if variant == .revokedDuringApproval { trust.revoke() }
                return $0 == record && variant != .denied
            }
            try require(result.inspection?.checks == .declared)
            try require(result.inspection?.origin == .declared && result.inspection?.quality == .full)
            try require((variant == .valid || variant == .rotated) && result.sha256 == original.archiveHash && result.size == original.archiveSize)
        } catch InspectionFailure.unsafe where variant == .hostile {
            try require(verified)
        } catch is CancellationError where variant == .cancelled {
            try require(verified)
        } catch StoreError.limit where variant == .noSpace {
            try require(verified)
        } catch StoreError.invalidTransition where variant == .superseded {
            try require(verified)
        } catch let failure as VerificationError {
            let target: VerificationError
            switch variant {
            case .revokedDuringApproval, .revokedDuringLookup:
                try require(verified)
                target = .stale
            case .noTrust: target = .stale
            case .unknownKey: target = .unapprovedKey
            case .caseAlias, .filenameAlias: target = .binding
            case .wrongNamespace, .wrongRole, .staleRevision, .crossProject, .keyMismatch: target = .binding
            case .badProvider, .badReceiptProvider: target = .providerHash
            case .receiptWhitespace, .replacedPair: target = .receiptHash
            case .altered, .substitutedFile: target = .ciphertextHash
            case .denied: target = .denied
            case .missing: target = .missingIdentity
            case .wrongPin: target = .executable
            case .timeout: target = .timeout
            case .corruptTag, .truncated, .wrongIdentity, .invalidHeader: target = .authentication
            case .overrun: target = .limit
            case .archiveHash, .short: target = .archiveMismatch
            default: throw failure
            }
            guard failure == target else {
                print("Unexpected outcome for \(variant) at transport=\(verified) with \(failure)")
                throw Failure.expectation
            }
            if target == .authentication { try require(verified) }
        }
        // A superseding revision still owns its original download reservation.
        try require(try await store.usage().reserved == (variant == .superseded ? item.bytes : 0))
        let state = try await store.snapshot(id)
        try require(state.verification == "unchecked")
        if [.hostile, .corruptTag, .truncated, .archiveHash, .short, .overrun, .invalidHeader, .substitutedFile].contains(variant) {
            try require(state.disposition == "quarantine" && state.job == "blocked")
        }
        if [.denied, .cancelled, .missing, .wrongPin, .timeout].contains(variant) {
            try require(state.disposition == "open")
        }
        for path in ["Retained/WsprryPi", "Retained/QRSSMac", "Staging"] {
            try require(FileManager.default.contentsOfDirectory(atPath: base.appendingPathComponent(path).path).isEmpty)
        }
    }

    private static func expectedSize(_ folder: String) throws -> Int { try load(folder + "receipt").count }
}

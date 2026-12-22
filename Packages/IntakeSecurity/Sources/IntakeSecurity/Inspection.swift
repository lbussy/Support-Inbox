import CryptoKit
import Darwin
import Foundation
import IntakePersistence

public enum InspectionOrigin: String, Sendable {
    case legacy = "Manual import · Unencrypted legacy ZIP"
    case localPair = "Manual import · Encrypted pair"
    case dropbox = "Dropbox · Direct upload"
    case declared = "Independently declared upload"
}

public struct InventoryEntry: Identifiable, Sendable {
    public var id: String { path }
    public let path: String
    public let bytes: Int
    public let preview: String?
}

/// The caller supplies only checks completed before entering the archive reader.
/// A report exists only after structural inspection succeeds.
public enum InspectionChecks: String, Sendable {
    case structure = "Archive structure passed"
    case encrypted = "Hashes matched receipt · Decryption succeeded · Archive structure passed"
    case declared = "Transport checks passed · Hashes matched receipt · Decryption succeeded · Archive structure passed"
}

public struct InspectionReport: Sendable {
    public let project: String
    public private(set) var directBinding: String? = nil
    fileprivate mutating func bind(_ cipher: Data, _ receipt: Data) { directBinding = Fingerprint.calculate(cipher).sha256 + Fingerprint.calculate(receipt).sha256 }
    public let origin: InspectionOrigin
    public static let warning = "Untrusted diagnostic content. Support Inbox cannot confirm which software created this archive."
    public let checks: InspectionChecks
    public let quality: CollectionQuality
    public let warnings: Int
    public let fingerprint: String
    public let issueNumber: String?
    public let duplicate: Bool
    public let entries: [InventoryEntry]
}

actor Inspector {
    static let shared = Inspector()

    func inspect(_ data: Data, project: Project, receipt: Receipt?, origin: InspectionOrigin,
                 duplicate: Bool, checks: InspectionChecks = .structure) throws -> InspectionReport {
        try Task.checkCancellation()
        let pi = project == .wsprrypi
        guard data.count <= (pi ? 64 : 50) * ArchiveReader.mib else { throw InspectionFailure.limit }
        var archive = ArchiveReader(pi: pi)
        if pi { try archive.tar(data) } else { try archive.zip(data) }
        let (quality, warnings) = try archive.validate(project: project, receipt: receipt)
        let entries = archive.files.map {
            InventoryEntry(path: $0.key, bytes: $0.value.size, preview: $0.value.preview)
        }.sorted { $0.path < $1.path }
        try archive.checkpoint()
        return InspectionReport(project: pi ? "WsprryPi" : "QRSSMac", origin: origin, checks: checks, quality: quality,
                                warnings: warnings, fingerprint: SHA256.hash(data: data).hex,
                                issueNumber: pi ? receipt?.issue?.split(separator: "/").last.map(String.init) : nil,
                                duplicate: duplicate, entries: entries)
    }
}

public enum ImportFailure: Error, Sendable {
    case quarantined(InspectionFailure)
    case alreadyBlocked
    case busy
}

/// A separate local store. A manual pair can never mint a TransportCheck.
public actor ManualInspection {
    private let root: URL
    private var store: Coordinator?
    private var busy = false
    private struct ZIPReview {
        let id: String
        let generation: Int
        let digest: String
        let definition: String
        let result: Task<Int, Error>
    }
    private var zipReview: ZIPReview?
    private var pairAdmissions = 0
    private var pendingReview: UUID?

    private let artworkWorker: URL?
    public init(root: URL, artworkWorker: URL? = nil) {
        self.root = root
        self.artworkWorker = artworkWorker
    }

    private func read(_ url: URL, maximum: Int) throws -> Data {
        guard url.isFileURL, !url.path.utf8.contains(0) else { throw InspectionFailure.source }
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw InspectionFailure.source }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var contents = Data()
        _ = try Fingerprint.read(handle, limit: maximum) { contents.append($0) }
        guard !contents.isEmpty else { throw InspectionFailure.source }
        return contents
    }

    public func legacyZIP(_ url: URL) async throws -> InspectionReport {
        guard !busy else { throw ImportFailure.busy }
        busy = true
        defer { busy = false }
        let bytes = try read(url, maximum: Int(Project.qrssmac.manualLimit))
        return try await review(bytes, project: .qrssmac, receipt: nil, origin: .legacy, decrypt: nil)
    }

    /// A flat Dropbox pair has an issue or invitation binding but no authenticated declaration.
    public func direct(_ selected: Data, receipt bytes: Data, issue: String?, approvedKeys: Set<String>,
                       age: Age, identities: any Identities,
                       approve: @Sendable (String, String) async -> Bool) async throws -> InspectionReport {
        guard !busy else { throw ImportFailure.busy }
        busy = true
        defer { busy = false }
        guard bytes.count <= 16384, selected.count <= Project.wsprrypi.encryptedLimit else {
            throw VerificationError.binding
        }
        let parsed = try Receipt(bytes, project: .wsprrypi)
        guard parsed.issue == issue.map({ "https://github.com/WsprryPi/WsprryPi/issues/" + $0 }) else {
            throw VerificationError.binding
        }
        guard approvedKeys.contains(parsed.key) else { throw VerificationError.unapprovedKey }
        var report = try await inspectPair(selected, bytes, parsed, .wsprrypi, .dropbox, age, identities, approve)
        report.bind(selected, bytes)
        return report
    }

    public func encrypted(_ url: URL, receipt: URL, wsprrypi: Bool, approvedKeys: Set<String>,
                          age: Age, identities: any Identities,
                          approve: @Sendable (String, String) async -> Bool) async throws -> InspectionReport {
        guard !busy else { throw ImportFailure.busy }
        busy = true
        defer { busy = false }
        let project: Project = wsprrypi ? .wsprrypi : .qrssmac
        let bytes = try read(receipt, maximum: 16384)
        let parsed = try Receipt(bytes, project: project)
        guard approvedKeys.contains(parsed.key) else { throw VerificationError.unapprovedKey }
        var names = [parsed.filename + ".receipt.json"]
        if wsprrypi { names.append(String(parsed.filename.dropLast(".tar.gz.age".count)) + ".receipt.json") }
        guard parsed.encryptedSize <= project.manualLimit,
              url.lastPathComponent.utf8.elementsEqual(parsed.filename.utf8),
              names.contains(where: { receipt.lastPathComponent.utf8.elementsEqual($0.utf8) })
        else { throw VerificationError.binding }
        let selected = try read(url, maximum: parsed.encryptedSize)
        return try await inspectPair(selected, bytes, parsed, project, .localPair, age, identities, approve)
    }

    private func inspectPair(_ selected: Data, _ bytes: Data, _ parsed: Receipt, _ project: Project,
                             _ origin: InspectionOrigin,
                             _ age: Age, _ identities: any Identities,
                             _ approve: @Sendable (String, String) async -> Bool) async throws -> InspectionReport {
        guard selected.count == parsed.encryptedSize, SHA256.hash(data: selected).hex == parsed.encryptedHash
        else { throw VerificationError.ciphertextHash }
        guard await approve(parsed.caseID, parsed.key) else { throw VerificationError.denied }
        return try await review(selected, project: project, receipt: bytes, origin: origin, decrypt: (parsed, age, identities))
    }

    private func review(_ data: Data, project: Project, receipt: Data?, origin: InspectionOrigin,
                        decrypt: (Receipt, Age, any Identities)?) async throws -> InspectionReport {
        try Task.checkCancellation()
        let digest = SHA256.hash(data: data)
        // The two UUID columns hold all 256 bits. Bind manual ciphertext to its exact receipt.
        var index = SHA256()
        index.update(data: Data(digest))
        if let receipt { index.update(data: receipt) }
        let key = Data(index.finalize())
        let item = Declaration(project: project, identity: key.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) },
                               revision: 1, artifact: key.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(fromByteOffset: 16, as: uuid_t.self)) },
                               bytes: Int64(data.count))
        let coordinator = try store ?? Coordinator(root: root)
        store = coordinator
        let id = try await coordinator.admitManual(item, sha256: Data(digest))
        let state = try await coordinator.snapshot(id)
        guard state.disposition == "open" else { throw ImportFailure.alreadyBlocked }
        let duplicate = state.job == "done"
        if !duplicate {
            let lease = try await coordinator.claim(id)
            do { try await coordinator.finish(lease, data: data) }
            catch { try await coordinator.fail(lease); throw error }
        }
        do {
            let handle = try await coordinator.openDownloaded(item)
            defer { try? handle.close() }
            guard try Fingerprint.read(handle, limit: data.count).sha256 == digest.hex else {
                throw InspectionFailure.correlation
            }
            if let (parsed, age, identities) = decrypt {
                return try await coordinator.withCiphertextSnapshot(for: item) { scratch in
                    let snapshot = SnapshotFile(scratch)
                    try snapshot.append(data)
                    try snapshot.finish()
                    let plain = try await age.authenticate(scratch, receipt: parsed, project: project,
                                                           identities: identities, collect: true) {
                        try Task.checkCancellation()
                    }
                    return try await Inspector.shared.inspect(plain, project: project, receipt: parsed,
                                                              origin: origin, duplicate: duplicate, checks: .encrypted)
                }
            }
            return try await Inspector.shared.inspect(data, project: project, receipt: nil,
                                                      origin: origin, duplicate: duplicate)
        } catch let failure as InspectionFailure {
            try await coordinator.quarantine(item)
            throw ImportFailure.quarantined(failure)
        } catch let failure as VerificationError where [.authentication, .archiveMismatch, .limit].contains(failure) {
            try await coordinator.quarantine(item)
            throw ImportFailure.quarantined(.correlation)
        }
    }
}

public struct LocalReview: Sendable {
    public let records: [DefinitionRecord]
    public fileprivate(set) var highest = [String: Int]()
    public fileprivate(set) var active = [String: Int]()
    public var changes: [DefinitionRecord] { records.filter { $0.revision > highest[$0.id, default: 0] } }
    fileprivate let token = UUID()
    fileprivate var generations = [String: Int]()
    fileprivate let device: dev_t
    fileprivate let folder: UInt64
    fileprivate let files: [String: UInt64]
}

extension ManualInspection {
    private func ledger() throws -> Coordinator {
        let coordinator = try store ?? Coordinator(root: root)
        store = coordinator
        return coordinator
    }

    public func installedProjects() async throws -> [DefinitionRecord] {
        try await ledger().definitions().filter { record in
            guard let policy = try? StandardReport(definition: record.bytes) else { return false }
            return policy.id == record.id && policy.revision == record.revision
                && policy.displayName == record.label
        }
    }

    private static let references = [
        "wsprrypi.json": Data(
            #"{"schemaVersion":1,"revision":1,"id":"wsprrypi","displayName":"WsprryPi","profile":"wsprrypi-v1","archive":"tar.gz","maxEncryptedBytes":26214400,"maxManualBytes":134217728}"#
                .utf8),
        "qrssmac.json": Data(
            #"{"schemaVersion":1,"revision":1,"id":"qrssmac","displayName":"QRSSMac","profile":"qrssmac-v1","archive":"zip","maxEncryptedBytes":52428800,"maxManualBytes":52428800}"#
                .utf8),
    ]

    private func publish(_ data: Data, name: String, in fd: Int32) throws {
        let temp = "." + UUID().uuidString
        let descriptor = openat(fd, temp, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw InspectionFailure.storage }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer {
            try? file.close()
            unlinkat(fd, temp, 0)
        }
        try file.write(contentsOf: data)
        try file.synchronize()
        guard renameatx_np(fd, temp, fd, name, UInt32(RENAME_EXCL)) == 0 else {
            throw InspectionFailure.storage
        }
    }

    public func exportDefinition(_ record: DefinitionRecord) async throws {
        let url = try await projectsFolder()
        guard let current = try await installedProjects().first(where: { $0.id == record.id }),
            current.generation == record.generation, current.bytes == record.bytes
        else { throw InspectionFailure.source }
        let policy = try StandardReport(definition: current.bytes)
        let fd = open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard fd >= 0 else { throw InspectionFailure.source }
        defer { close(fd) }
        try publish(current.bytes, name: policy.id + ".json", in: fd)
    }

    public func projectsFolder() async throws -> URL {
        let store = try ledger()
        let seeded = try await store.projectsSeeded()
        let url = root.appendingPathComponent("Projects", isDirectory: true)
        if !seeded {
            guard mkdir(url.path, 0o700) == 0 || errno == EEXIST else { throw InspectionFailure.storage }
        }
        let fd = open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard fd >= 0 else { throw InspectionFailure.source }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_uid == geteuid(), info.st_mode & 0o777 == 0o700
        else { throw InspectionFailure.source }
        if !seeded {
            for (name, data) in Self.references {
                if fstatat(fd, name, &info, AT_SYMLINK_NOFOLLOW) == 0 {
                    let existing = try StableInput(url.appendingPathComponent(name), maximum: 262144)
                    guard try existing.bytes() == data else { throw InspectionFailure.source }
                } else {
                    guard errno == ENOENT else { throw InspectionFailure.source }
                    try publish(data, name: name, in: fd)
                }
            }
            try await store.finishProjectSetup()
        }
        return url
    }

    private func scan(_ installed: [DefinitionRecord]) throws -> LocalReview {
        let url = root.appendingPathComponent("Projects", isDirectory: true)
        let fd = open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard fd >= 0 else { throw InspectionFailure.source }
        guard let stream = fdopendir(fd) else {
            close(fd)
            throw InspectionFailure.source
        }
        defer { closedir(stream) }
        var dir = stat()
        guard fstat(fd, &dir) == 0, dir.st_uid == geteuid(), dir.st_mode & 0o777 == 0o700
        else { throw InspectionFailure.source }
        var records = [DefinitionRecord]()
        var files = [String: UInt64]()
        var total = 0
        for _ in 0..<256 {
            errno = 0
            guard let entry = readdir(stream) else {
                guard errno == 0 else { throw InspectionFailure.source }
                var current = stat()
                guard lstat(url.path, &current) == 0, current.st_dev == dir.st_dev,
                    current.st_ino == dir.st_ino else { throw InspectionFailure.source }
                return LocalReview(records: records.sorted { $0.id < $1.id },
                    device: dir.st_dev, folder: dir.st_ino, files: files)
            }
            let name = withUnsafeBytes(of: entry.pointee.d_name) {
                String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
            }
            guard !name.hasPrefix("."), name.lowercased().hasSuffix(".json") else { continue }
            guard name.wholeMatch(of: /[a-z][a-z0-9-]{0,47}\.json/) != nil, files.count < 66
            else { throw InspectionFailure.source }
            var before = stat()
            guard fstatat(fd, name, &before, AT_SYMLINK_NOFOLLOW) == 0, before.st_mode & S_IFMT == S_IFREG,
                before.st_flags & UInt32(SF_DATALESS) == 0, before.st_mode & 0o022 == 0,
                before.st_dev == dir.st_dev
            else { throw InspectionFailure.source }
            let child = openat(fd, name, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
            guard child >= 0 else { throw InspectionFailure.source }
            let handle = FileHandle(fileDescriptor: child, closeOnDealloc: true)
            defer { try? handle.close() }
            var info = stat()
            guard fstat(child, &info) == 0, info.st_ino == before.st_ino, info.st_dev == before.st_dev,
                info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1,
                info.st_uid == geteuid(), (1...262144).contains(info.st_size),
                let data = try handle.read(upToCount: 262145), data.count == info.st_size
            else { throw InspectionFailure.source }
            var after = stat()
            guard fstatat(fd, name, &after, AT_SYMLINK_NOFOLLOW) == 0, after.st_ino == info.st_ino,
                after.st_ctimespec.tv_sec == info.st_ctimespec.tv_sec,
                after.st_ctimespec.tv_nsec == info.st_ctimespec.tv_nsec
            else { throw InspectionFailure.source }
            if let reference = Self.references[name] {
                guard data == reference else { throw InspectionFailure.source }
                files[name] = info.st_ino
                continue
            }
            total += data.count
            guard total <= 2_097_152 else { throw InspectionFailure.limit }
            let candidate = try StandardReport(definition: data)
            guard name == candidate.id + ".json", files[name] == nil else { throw InspectionFailure.source }
            files[name] = info.st_ino
            let old = installed.first { $0.id == candidate.id }
            records.append(
                DefinitionRecord(
                    id: candidate.id, revision: candidate.revision, label: candidate.displayName,
                    bytes: data, generation: old?.generation ?? 0, enabled: old?.enabled ?? true))
        }
        throw InspectionFailure.limit
    }

    public func previewLocal() async throws -> LocalReview {
        guard !busy else { throw ImportFailure.busy }
        busy = true
        defer { busy = false }
        pendingReview = nil
        _ = try await projectsFolder()
        let installed = try await installedProjects()
        var review = try scan(installed)
        review.generations = Dictionary(uniqueKeysWithValues: installed.map { ($0.id, $0.generation) })
        review.active = Dictionary(uniqueKeysWithValues: installed.map { ($0.id, $0.revision) })
        for candidate in review.records where review.active[candidate.id] != nil {
            let versions = try await revisions(candidate.id)
            guard let highest = versions.first?.revision else { throw InspectionFailure.storage }
            review.highest[candidate.id] = highest
            if candidate.revision <= highest {
                guard versions.contains(where: { $0.bytes == candidate.bytes }) else {
                    throw InspectionFailure.correlation
                }
            }
        }
        try Task.checkCancellation()
        pendingReview = review.token
        return review
    }

    public func applyLocal(_ review: LocalReview, samples: [String: URL]) async throws {
        guard !busy else { throw ImportFailure.busy }
        guard pendingReview == review.token else { throw InspectionFailure.source }
        pendingReview = nil
        busy = true
        defer { busy = false }
        let installed = try await installedProjects()
        for record in review.changes {
            try Task.checkCancellation()
            guard let sample = samples[record.id] else { throw InspectionFailure.source }
            let policy = try StandardReport(definition: record.bytes)
            _ = try policy.inspect(zip: StableInput(sample, maximum: policy.maxArchiveBytes).bytes())
        }
        let fresh = try scan(installed)
        guard fresh.files == review.files, fresh.folder == review.folder, fresh.device == review.device,
            fresh.records.map(\.digest) == review.records.map(\.digest)
        else { throw InspectionFailure.source }
        try Task.checkCancellation()
        guard !review.changes.isEmpty else { return }
        try await ledger().applyDefinitions(review.changes, expectedGenerations: review.generations)
    }

    public func history(_ project: String) async throws -> [StandardCase] {
        try await ledger().standardCases(project: project)
    }

    public func importZIP(_ url: URL, for record: DefinitionRecord) async throws -> Int {
        try Task.checkCancellation()
        guard !busy || zipReview != nil else { throw ImportFailure.busy }
        let policy = try StandardReport(definition: record.bytes)
        guard policy.id == record.id, policy.revision == record.revision else {
            throw InspectionFailure.correlation
        }
        let bytes = try StableInput(url, maximum: policy.maxArchiveBytes).bytes()
        let digest = SHA256.hash(data: bytes).hex
        if let owner = zipReview {
            guard owner.id == record.id, owner.generation == record.generation,
                owner.definition == record.digest, owner.digest == digest else { throw ImportFailure.busy }
            let result = try await owner.result.value
            try Task.checkCancellation()
            return result
        }
        busy = true
        defer { zipReview = nil; busy = false }
        let result = Task {
            let id = try await ledger().saveStandardZIP(bytes, project: record.id, generation: record.generation)
            return try await inspectStored(id, project: record.id)
        }
        zipReview = ZIPReview(id: record.id, generation: record.generation, digest: digest,
                              definition: record.digest, result: result)
        return try await withTaskCancellationHandler {
            try await result.value
        } onCancel: { result.cancel() }
    }

    public func reopen(_ item: StandardCase) async throws -> Int {
        guard !busy else { throw ImportFailure.busy }
        busy = true
        defer { busy = false }
        guard item.uuid.isEmpty else { throw VerificationError.denied }
        return try await inspectStored(item.id, project: item.project)
    }

    private func inspectStored(_ id: Int64, project: String) async throws -> Int {
        let coordinator = try ledger()
        let (bytes, definition, generation) = try await coordinator.standardOriginal(id, project: project)
        let policy = try StandardReport(definition: definition)
        guard policy.id == project else { throw InspectionFailure.correlation }
        let count: Int
        do { count = try policy.inspect(zip: bytes) } catch let failure as InspectionFailure {
            try await coordinator.recordStandardInspection(id, project: project, valid: false, generation: generation)
            throw failure
        }
        try Task.checkCancellation()
        try await coordinator.recordStandardInspection(id, project: project, valid: true, generation: generation)
        return count
    }
}

extension ManualInspection {
    public func createManualProject(id: String, label: String) async throws {
        let bytes = try JSONSerialization.data(
            withJSONObject: [
                "schemaVersion": 1, "id": id, "displayName": label, "revision": 1,
                "archive": "zip", "maxArchiveBytes": 8_388_608, "profile": "standard-report-v1",
            ], options: [.sortedKeys])
        let policy = try StandardReport(definition: bytes)
        try await ledger().applyDefinitions([
            DefinitionRecord(
                id: policy.id, revision: 1,
                label: policy.displayName, bytes: bytes, generation: 0, enabled: true)
        ])
    }
}

extension ManualInspection {
    public func admitPair(
        receipt: URL, project: DefinitionRecord, key: String, recipient: String = "",
        authorized: @Sendable () async -> Bool
    ) async throws -> Int64 {
        try await admitPairWithStatus(receipt: receipt, project: project, key: key, recipient: recipient,
                                      authorized: authorized).id
    }

    public func admitPairWithStatus(
        receipt: URL, project: DefinitionRecord, key: String, recipient: String = "",
        authorized: @Sendable () async -> Bool
    ) async throws -> (id: Int64, becameReady: Bool) {
        // No decryption or shared scratch here. Bound snapshots while allowing overlapping
        // manual and watched arrivals to coalesce in the coordinator transaction.
        guard pairAdmissions < 4 else { throw ImportFailure.busy }
        pairAdmissions += 1
        defer { pairAdmissions -= 1 }
        let name = receipt.lastPathComponent
        guard name.hasSuffix(".receipt.json"), name.utf8.count == 49 else { throw VerificationError.binding }
        let policy = try StandardReport(definition: project.bytes)
        let source = try StableInput(receipt, maximum: 16384)
        let archive = try StableInput(
            receipt.deletingLastPathComponent().appendingPathComponent(
                String(name.prefix(36)) + ".zip.age"), maximum: policy.maxArchiveBytes + 65536)
        let data = try source.bytes()
        let ciphertext = try archive.bytes()
        let pair = try StandardPair(receipt: data, ciphertext: ciphertext, name: name, policy: policy, key: key)
        guard policy.id == project.id, await authorized() else { throw VerificationError.denied }
        try source.verify()
        try archive.verify()
        try Task.checkCancellation()
        return try await ledger().admitStandardZIP(
            ciphertext, project: project.id, generation: project.generation,
            uuid: pair.uuid, receipt: pair.receiptDigest, keyLabel: key, recipient: recipient)
    }

    public func decrypt(
        _ item: StandardCase, receipt: URL, age: Age,
        lookup: @Sendable () throws -> Data, authorized: @Sendable () async -> Bool,
        approve: @Sendable () async -> Bool
    ) async throws -> Int {
        guard !busy, !item.uuid.isEmpty else { throw VerificationError.denied }
        busy = true
        defer { busy = false }
        let coordinator = try ledger()
        let (ciphertext, definition, generation) = try await coordinator.standardOriginal(item.id, project: item.project)
        let source = try StableInput(receipt, maximum: 16384)
        let policy = try StandardReport(definition: definition)
        let pair = try StandardPair(
            receipt: source.bytes(), ciphertext: ciphertext, name: receipt.lastPathComponent,
            policy: policy, key: item.keyLabel)
        guard pair.receiptDigest == item.receipt, item.uuid == pair.uuid, policy.id == item.project,
            await authorized(), await approve(), await authorized()
        else { throw VerificationError.denied }
        try source.verify()
        do {
            let count = try await coordinator.withStandardCiphertext(size: Int64(ciphertext.count)) { handle in
                let snapshot = SnapshotFile(handle)
                try snapshot.append(ciphertext)
                try snapshot.finish()
                try Task.checkCancellation()
                guard await authorized() else { throw VerificationError.denied }
                try await coordinator.checkReview(item.project, generation: generation)
                try source.verify()
                var plain = try await age.authenticate(
                    handle, size: pair.zipSize, hash: pair.zipDigest,
                    collect: true, lookup: lookup
                ) {
                    guard await authorized() else { throw VerificationError.denied }
                    try await coordinator.checkReview(item.project, generation: generation)
                    try source.verify()
                }
                defer { plain.resetBytes(in: plain.startIndex..<plain.endIndex) }
                return try policy.inspect(zip: plain)
            }
            try Task.checkCancellation()
            guard await authorized() else { throw VerificationError.denied }
            try source.verify()
            try await coordinator.recordStandardInspection(item.id, project: item.project, valid: true, generation: generation)
            return count
        } catch {
            if error is InspectionFailure && (error as? InspectionFailure) != .source
                || [VerificationError.authentication, .archiveMismatch, .limit].contains(where: {
                    $0 == error as? VerificationError
                })
            {
                try Task.checkCancellation()
                guard await authorized() else { throw VerificationError.denied }
                try source.verify()
                try await coordinator.recordStandardInspection(item.id, project: item.project, valid: false, generation: generation)
            }
            throw error
        }
    }
}

public struct ProjectArtwork: Codable, Sendable {
    public struct Image: Codable, Sendable {
        public let width, height: Int
        public let pixels: Data
        public let source: String

        init(_ data: Data, worker: URL?) throws {
            let image = try worker.map { try StaticArtwork(png: data, worker: $0) } ?? StaticArtwork(png: data)
            width = image.width
            height = image.height
            pixels = image.rgba
            source = SHA256.hash(data: data).hex
        }
    }
    public var icon, logo: Image?
}

public struct StagedReview: Sendable {
    public let project: DefinitionRecord
    public let proposed: DefinitionRecord?
    public let artwork: ProjectArtwork?
    fileprivate let source: URL
    public let localAlternative: DefinitionRecord?
    fileprivate let localFiles: [String: UInt64]?
    fileprivate let scanID: [String]
    fileprivate let generation: Int
    fileprivate let includeConfiguration, includeBranding: Bool
}

extension ManualInspection {
    public func artwork(_ id: String) async throws -> ProjectArtwork? {
        guard let record = try await ledger().artwork(id), !record.pixels.isEmpty else { return nil }
        return try JSONDecoder().decode(ProjectArtwork.self, from: record.pixels)
    }

    public func resetArtwork(_ id: String) async throws {
        let store = try ledger()
        let generation = try await store.artwork(id)?.generation ?? 0
        try await store.applyDefinitions(
            [], branding: ArtworkRecord(id: id, generation: generation, pixels: Data()))
    }

    public func revisions(_ id: String) async throws -> [DefinitionRecord] {
        try await ledger().revisions(id).map { record in
            let policy = try StandardReport(definition: record.bytes)
            guard policy.id == id, policy.revision == record.revision else {
                throw InspectionFailure.correlation
            }
            return DefinitionRecord(
                id: id, revision: policy.revision, label: policy.displayName, bytes: record.bytes,
                generation: record.generation, enabled: record.enabled)
        }
    }

    public func rollback(_ record: DefinitionRecord, sample: URL) async throws {
        let policy = try StandardReport(definition: record.bytes)
        _ = try policy.inspect(zip: StableInput(sample, maximum: policy.maxArchiveBytes).bytes())
        try await ledger().applyDefinitions([record], rollback: true)
    }

    public func enable(_ record: DefinitionRecord, enabled: Bool) async throws {
        _ = try StandardReport(definition: record.bytes)
        try await ledger().setStandardEnabled(record, enabled: enabled)
    }

    public func stage(_ record: DefinitionRecord, folder: URL, configuration: Bool, branding: Bool) async throws
        -> StagedReview
    {
        var tokens = [String]()
        var proposed: DefinitionRecord?
        let prior = branding ? try await ledger().artwork(record.id) : nil
        var artwork =
            try prior.flatMap {
                $0.pixels.isEmpty ? nil : try JSONDecoder().decode(ProjectArtwork.self, from: $0.pixels)
            } ?? ProjectArtwork()
        var changed = false
        for (name, include) in [("Configuration", configuration), ("Branding", branding)] where include {
            let directory = folder.appendingPathComponent(name, isDirectory: true)
            let fd = open(directory.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW_ANY)
            if fd < 0 && errno == ENOENT { continue }
            guard fd >= 0 else { throw InspectionFailure.source }
            guard let stream = fdopendir(fd) else {
                close(fd)
                throw InspectionFailure.source
            }
            defer { closedir(stream) }
            var info = stat()
            guard fstat(fd, &info) == 0, info.st_flags & UInt32(SF_DATALESS) == 0 else {
                throw InspectionFailure.source
            }
            tokens.append("\(name)-\(info.st_dev)-\(info.st_ino)")
            var count = 0
            while true {
                errno = 0
                guard let entry = readdir(stream) else {
                    guard errno == 0 else { throw InspectionFailure.source }
                    break
                }
                count += 1
                guard count <= 64 else { throw InspectionFailure.limit }
                let file = withUnsafeBytes(of: entry.pointee.d_name) {
                    String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
                }
                if file.hasPrefix(".") { continue }
                if name == "Configuration" {
                    guard file.lowercased().hasSuffix(".json") else { continue }
                    guard file == record.id + ".json", proposed == nil else { throw InspectionFailure.source }
                } else {
                    guard ["icon.png", "logo.png"].contains(file.lowercased()) else { continue }
                    guard file == file.lowercased() else { throw InspectionFailure.source }
                }
                let input = try StableInput(
                    directory.appendingPathComponent(file),
                    maximum: name == "Configuration" ? 262144 : 1_048_576)
                var actual = stat()
                guard fstat(input.directory.fileDescriptor, &actual) == 0, actual.st_dev == info.st_dev,
                    actual.st_ino == info.st_ino
                else { throw InspectionFailure.source }
                let bytes = try input.bytes()
                tokens.append("\(file)-\(input.info.st_ino)-\(SHA256.hash(data:bytes).hex)")
                if name == "Configuration" {
                    let policy = try StandardReport(definition: bytes)
                    guard policy.id == record.id else { throw InspectionFailure.correlation }
                    proposed = DefinitionRecord(
                        id: record.id, revision: policy.revision, label: policy.displayName,
                        bytes: bytes, generation: record.generation, enabled: record.enabled)
                } else {
                    if file == "icon.png" {
                        artwork.icon = try ProjectArtwork.Image(bytes, worker: artworkWorker)
                    } else {
                        artwork.logo = try ProjectArtwork.Image(bytes, worker: artworkWorker)
                    }
                    changed = true
                }
            }
        }
        let local = configuration ? try await previewLocal() : nil
        let alternative = local?.records.first { $0.id == record.id && $0.bytes != proposed?.bytes }
        return StagedReview(
            project: record, proposed: proposed, artwork: changed ? artwork : nil, source: folder,
            localAlternative: alternative, localFiles: local?.files, scanID: tokens.sorted(),
            generation: prior?.generation ?? 0,
            includeConfiguration: configuration, includeBranding: branding)
    }

    public func applyStage(
        _ review: StagedReview, sample: URL?, preferFolder: Bool = false, authorized: @Sendable () async -> Bool
    ) async throws {
        if review.proposed != nil && review.localAlternative != nil && !preferFolder {
            throw InspectionFailure.correlation
        }
        if let record = review.proposed, record.bytes != review.project.bytes {
            guard let sample else { throw InspectionFailure.source }
            let policy = try StandardReport(definition: record.bytes)
            _ = try policy.inspect(zip: StableInput(sample, maximum: policy.maxArchiveBytes).bytes())
        }
        guard await authorized() else { throw VerificationError.denied }
        let fresh = try await stage(
            review.project, folder: review.source, configuration: review.includeConfiguration,
            branding: review.includeBranding)
        guard fresh.scanID == review.scanID, fresh.localFiles == review.localFiles,
            fresh.localAlternative?.digest == review.localAlternative?.digest, await authorized()
        else { throw InspectionFailure.source }
        let branding = try review.artwork.map { value in
            ArtworkRecord(
                id: review.project.id, generation: review.generation, pixels: try JSONEncoder().encode(value))
        }
        // Even a branding-only change must be bound to the project generation reviewed.
        try await ledger().applyDefinitions([review.proposed ?? review.project], branding: branding)
    }
}

extension ManualInspection {
    public func backup(to root: URL) async throws {
        guard !busy else { throw ImportFailure.busy }
        busy = true
        defer { busy = false }
        try await ledger().backupManualStore(to: root)
    }

    public func installationID() async throws -> String {
        try await ledger().installationID()
    }
}

extension ManualInspection {
    public func conflicts(_ project: String) async throws -> [String] {
        try await ledger().conflicts(project)
    }
}

extension ManualInspection {
    public func prepareKey(_ key: ProjectKey) async throws {
        try await ledger().prepareKey(key.project, reference: key.reference)
    }

    public func finishKey(_ key: ProjectKey) async throws {
        try await ledger().finishKey(key.project, reference: key.reference)
    }
}

extension ManualInspection {
    public func legacyHistory() async throws -> [LegacyCase] {
        try await ledger().legacyHistory()
    }
}

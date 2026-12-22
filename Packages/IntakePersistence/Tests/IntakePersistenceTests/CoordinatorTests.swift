import CryptoKit
import Foundation
import Testing
@testable import IntakePersistence

private func fixture(_ body: (URL) async throws -> Void) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false,
                                            attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: root) }
    try await body(root)
}

@Test func rejectsCloudAndRedirectedStorageBeforeCreation() async throws {
    try await fixture { parent in
        let fm = FileManager.default
        for name in ["Dropbox", "OneDrive - Personal", "CloudStorage", "Mobile Documents", "iCloud Drive"] {
            let root = parent.appendingPathComponent(name)
            await expectFailure(.unsafePath) { _ = try Coordinator(root: root) }
            #expect(!fm.fileExists(atPath: root.path))
        }
        let link = parent.appendingPathComponent("Redirect")
        try fm.createSymbolicLink(at: link, withDestinationURL: parent)
        let child = link.appendingPathComponent("Private")
        await expectFailure(.unsafePath) { _ = try Coordinator(root: child) }
        #expect(!fm.fileExists(atPath: child.path))
    }
}

private func sample(_ bytes: Int64 = 4, project: Project = .wsprrypi, id: UUID = UUID(),
                    revision: Int64 = 1) -> Declaration {
    Declaration(project: project, identity: id, revision: revision, artifact: UUID(), bytes: bytes)
}

private func expectFailure(_ expected: StoreError, _ operation: () async throws -> Void) async {
    do {
        try await operation()
        Issue.record("Unexpected success")
    } catch {
        #expect(error as? StoreError == expected)
    }
}

@Test func importAndRestart() async throws {
    try await fixture { root in
        let item = sample()
        func firstRun() async throws {
            let store = try Coordinator(root: root)
            let id = try await store.admit(item)
            let lease = try await store.claim(id)
            await expectFailure(.invalidTransition) { _ = try await store.claim(id) }
            await expectFailure(.conflict) { try await store.finish(lease, data: Data(count: 5)) }
            try await store.finish(lease, data: Data(count: 4))
            await expectFailure(.invalidTransition) { try await store.fail(lease) }
            await expectFailure(.invalidTransition) { try await store.finish(lease, data: Data(count: 4)) }
        }
        try await firstRun()
        let store = try Coordinator(root: root)
        let id = try await store.admit(item)
        let state = try await store.snapshot(id)
        #expect(state.transport == "downloaded" && state.verification == "unchecked" && state.job == "done")
        let usage = try await store.usage()
        #expect(usage.stored == 4 && usage.reserved == 0)
        let retained = root.appendingPathComponent("Retained/WsprryPi")
        #expect(try FileManager.default.contentsOfDirectory(atPath: retained.path).isEmpty)
    }
}

@Test func reservedStorageNeverAcceptsContent() async throws {
    try await fixture { root in
        let vault = try Vault(root: root)
        let fm = FileManager.default
        let legacy = root.appendingPathComponent("Verified")
        #expect(!fm.fileExists(atPath: legacy.path))
        try fm.createDirectory(at: legacy, withIntermediateDirectories: false,
                               attributes: [.posixPermissions: 0o700])
        _ = try vault.inventory()
        for folder in ["Retained/WsprryPi", "Verified"] {
            let file = root.appendingPathComponent(folder + "/unexpected")
            try Data([42]).write(to: file)
            #expect(throws: StoreError.unsafePath) { try vault.inventory() }
            #expect(try Data(contentsOf: file) == Data([42]))
            try fm.removeItem(at: file)
        }
        try fm.createSymbolicLink(at: legacy.appendingPathComponent("QRSSMac"), withDestinationURL: root)
        #expect(throws: StoreError.unsafePath) { try vault.inventory() }
    }
}

@Test func concurrencyAndRevisionFence() async throws {
    try await fixture { root in
        let store = try Coordinator(root: root)
        let item = sample()
        let ids = try await withThrowingTaskGroup(of: Int64.self) { group in
            for _ in 0..<24 { group.addTask { try await store.admit(item) } }
            var values = Set<Int64>()
            for try await value in group { values.insert(value) }
            return values
        }
        #expect(ids.count == 1)
        let first = try #require(ids.first)
        let old = try await store.claim(first)
        await expectFailure(.conflict) { _ = try await store.admit(sample(id: item.identity)) }
        let newer = try await store.admit(sample(id: item.identity, revision: 2))
        #expect(newer != first)
        let oldState = try await store.snapshot(first)
        #expect(oldState.disposition == "stale" && oldState.job == "blocked")
        await expectFailure(.invalidTransition) { try await store.finish(old, data: Data(count: 4)) }
        await expectFailure(.conflict) { _ = try await store.admit(item) }
        let other = try await store.admit(sample(project: .qrssmac, id: item.identity))
        #expect(other != first && other != newer)
        await expectFailure(.locked) { _ = try Coordinator(root: root) }
        _ = try await store.usage()
    }
}

@Test func pageRollbackAndReplay() async throws {
    try await fixture { root in
        let store = try Coordinator(root: root)
        let item = sample()
        await expectFailure(.conflict) {
            _ = try await store.ingest([item, sample(id: item.identity)], project: .wsprrypi, after: 0)
        }
        let events = try await store.history()
        #expect(events.isEmpty)
        let page = try await store.ingest([item, item], project: .wsprrypi, after: 0)
        #expect(page[0] == page[1])
        await expectFailure(.conflict) { _ = try await store.ingest([item], project: .wsprrypi, after: 0) }
        await expectFailure(.conflict) { _ = try await store.ingest([item], project: .qrssmac, after: 0) }
        let cursor = try await store.cursor(.wsprrypi)
        #expect(cursor == 1)
    }
}

@Test func durableRetries() async throws {
    try await fixture { root in
        let item = sample()
        func failure(_ clock: Int64, crash: Bool) async throws -> Lease {
            let store = try Coordinator(root: root, now: { clock })
            let id = try await store.admit(item)
            let lease = try await store.claim(id)
            if !crash { try await store.fail(lease) }
            return lease
        }
        let old = try await failure(0, crash: true)
        func recover() async throws {
            let store = try Coordinator(root: root, now: { 10 })
            let state = try await store.snapshot(old.submission)
            #expect(state.failures == 1 && state.due == 25)
            let early = try await store.dueJobs(for: item.project)
            #expect(early.isEmpty)
            await expectFailure(.invalidTransition) { _ = try await store.claim(old.submission) }
        }
        try await recover()
        _ = try await failure(25, crash: false)
        _ = try await failure(55, crash: false)
        let store = try Coordinator(root: root, now: { 115 })
        let due = try await store.dueJobs(for: item.project)
        #expect(due == [old.submission])
        let last = try await store.claim(old.submission)
        await expectFailure(.invalidTransition) { try await store.fail(old) }
        try await store.fail(last)
        let state = try await store.snapshot(last.submission)
        #expect(state.failures == 4 && state.job == "blocked" && state.disposition == "review")
        await expectFailure(.invalidTransition) { _ = try await store.claim(last.submission) }
    }
}

@Test(arguments: [Checkpoint.writing, .written, .moved])
func interruption(_ point: Checkpoint) async throws {
    try await fixture { root in
        let item = sample(90000)
        func interrupted() async throws {
            let store = try Coordinator(root: root, now: { 0 }, interrupt: {
                if $0 == point { throw StoreError.unavailable }
            })
            let id = try await store.admit(item)
            let lease = try await store.claim(id)
            await expectFailure(.unavailable) { try await store.finish(lease, data: Data(count: 90000)) }
        }
        try await interrupted()
        let store = try Coordinator(root: root)
        let id = try await store.admit(item)
        let state = try await store.snapshot(id)
        let usage = try await store.usage()
        #expect(state.disposition == "quarantine" && state.verification == "unchecked")
        #expect(usage.stored == (point == .writing ? 65536 : 90000))
        await expectFailure(.invalidTransition) { _ = try await store.claim(id) }
    }
}

@Test func budgetAndLimits() async throws {
    try await fixture { root in
        let store = try Coordinator(root: root, limits: Limits(bytes: 8, outstanding: 1))
        for project in Project.allCases {
            await expectFailure(.limit) { _ = try await store.admit(sample(project.encryptedLimit + 1, project: project)) }
        }
        await expectFailure(.limit) { _ = try await store.admit(sample(0)) }
        let id = try await store.admit(sample())
        await expectFailure(.limit) { _ = try await store.admit(sample(1)) }
        let lease = try await store.claim(id)
        try await store.finish(lease, data: Data(count: 4))
        await expectFailure(.limit) { _ = try await store.admit(sample(5)) }
        _ = try await store.admit(sample(4))
        let usage = try await store.usage()
        #expect(usage.stored == 4 && usage.reserved == 4)
    }
    try await fixture { root in
        let store = try Coordinator(root: root, limits: Limits(reserve: .max))
        await expectFailure(.limit) { _ = try await store.admit(sample()) }
    }
}

@Test func changedSpaceAndUnmatchedEvidence() async throws {
    try await fixture { root in
        let store = try Coordinator(root: root, limits: Limits(bytes: 6))
        let id = try await store.admit(sample())
        let lease = try await store.claim(id)
        let unknown = root.appendingPathComponent("Staging/orphan")
        try Data(count: 3).write(to: unknown)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: unknown.path)
        await expectFailure(.limit) { try await store.finish(lease, data: Data(count: 4)) }
        try await store.fail(lease)
        let usage = try await store.usage()
        #expect(usage.unmatchedFiles == 1 && usage.stored == 3 && usage.reserved == 4)
        #expect(try Data(contentsOf: unknown).count == 3)
    }
}

@Test func privateFilesAndLinks() async throws {
    try await fixture { root in
        let link = root.appendingPathComponent("Incoming")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: root)
        #expect(throws: StoreError.unsafePath) { _ = try Coordinator(root: root) }
    }
    try await fixture { root in
        let store = try Coordinator(root: root)
        for (path, mode) in [("Database/support-inbox.sqlite", 0o600), ("Incoming", 0o700), ("Retained", 0o700)] {
            let attrs = try FileManager.default.attributesOfItem(atPath: root.appendingPathComponent(path).path)
            #expect(attrs[.posixPermissions] as? Int == mode)
        }
        let link = root.appendingPathComponent("Staging/link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: root)
        await expectFailure(.unsafePath) { _ = try await store.admit(sample()) }
    }
}

@Test func databaseBackupAndMissingArtifact() async throws {
    try await fixture { parent in
        let root = parent.appendingPathComponent("original")
        let backup = parent.appendingPathComponent("backup")
        let store = try Coordinator(root: root)
        let id = try await store.admit(sample())
        let lease = try await store.claim(id)
        try await store.finish(lease, data: Data(count: 4))
        let existing = parent.appendingPathComponent("existing")
        try FileManager.default.createDirectory(at: existing, withIntermediateDirectories: false)
        await expectFailure(.conflict) { try await store.backup(to: existing) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: existing.path).isEmpty)
        let alias = parent.appendingPathComponent("alias")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: root)
        await expectFailure(.conflict) { try await store.backup(to: alias.appendingPathComponent("nested")) }
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("nested").path))
        try await store.backup(to: backup)
        await expectFailure(.conflict) { try await store.backup(to: backup) }
        let restored = try Coordinator(root: backup)
        let result = try await restored.snapshot(id)
        let original = try await store.snapshot(id)
        #expect(result.disposition == "quarantine" && original.job == "done")
        let history = try await restored.history()
        #expect(history.first == "quarantine")
    }
}

@Test func simulatedUpgradeAndFutureVersionRejection() async throws {
    try await fixture { root in
        let vault = try Vault(root: root)
        let db = try vault.database()
        try db.migrate(Array(Database.steps.prefix(1)))
        try db.run("UPDATE projects SET enabled=0 WHERE id='qrssmac'")
        try db.migrate()
        #expect(try db.scalar("SELECT count(*) FROM dropbox_pages") == "0")
        let simulated = Database.steps + [["CREATE TABLE test_only(value INTEGER) STRICT"]]
        try db.migrate(simulated)
        try db.migrate(simulated)
        #expect(try db.scalar("SELECT enabled FROM projects WHERE id='qrssmac'") == "0")
        #expect(try db.scalar("SELECT count(*) FROM schema_migrations") == "5")
        #expect(throws: StoreError.database) {
            _ = try db.run("INSERT INTO processing_jobs(submission,state) VALUES (99,'queued')")
        }
        #expect(throws: StoreError.schema) { try db.migrate() }
    }
}

@Test func directoryReplacementAndCollision() async throws {
    try await fixture { root in
        let store = try Coordinator(root: root)
        let lease = try await store.claim(store.admit(sample()))
        let staging = root.appendingPathComponent("Staging")
        try FileManager.default.moveItem(at: staging, to: root.appendingPathComponent("Old"))
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        await expectFailure(.unsafePath) { try await store.finish(lease, data: Data(count: 4)) }
    }
    try await fixture { root in
        let store = try Coordinator(root: root)
        let lease = try await store.claim(store.admit(sample()))
        let target = root.appendingPathComponent("Incoming/" + lease.token.uuidString)
        let prior = Data([1, 2, 3, 4])
        try prior.write(to: target)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
        await expectFailure(.unsafePath) { try await store.finish(lease, data: Data(count: 4)) }
        try await store.fail(lease)
        #expect(try Data(contentsOf: target) == prior)
        let state = try await store.snapshot(lease.submission)
        #expect(state.disposition == "quarantine")
        await expectFailure(.conflict) {
            try await store.backup(to: root.appendingPathComponent("Retained/backup"))
        }
    }
}

@Test func boundedHistoryAndVerificationFence() async throws {
    try await fixture { root in
        let vault = try Vault(root: root)
        let db = try vault.database()
        try db.migrate()
        try db.run("INSERT INTO submissions(project,identity,revision,artifact,bytes) VALUES ('qrssmac','test',1,'test',1)")
        try db.run("""
            WITH RECURSIVE seq(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM seq WHERE i<505)
            INSERT INTO processing_events(submission,kind) SELECT 1,'queued' FROM seq
            """)
        #expect(throws: StoreError.database) {
            _ = try db.run("UPDATE submissions SET verification='verified'")
        }
        #expect(try db.scalar("SELECT verification FROM submissions") == "unchecked")
        #expect(try db.scalar("SELECT count(*) FROM processing_events") == "500")
        #expect(try db.scalar("SELECT min(id) FROM processing_events") == "6")
    }
}

@Test func disabledProfileAndLateMigrationFailure() async throws {
    try await fixture { root in
        func seed() throws {
            let vault = try Vault(root: root)
            let db = try vault.database()
            try db.migrate()
            try db.run("UPDATE projects SET enabled=0 WHERE id='wsprrypi'")
            let broken = Database.steps + [[
                "CREATE TABLE test_only(value INTEGER) STRICT",
                "CREATE TABLE projects(duplicate INTEGER)"
            ]]
            #expect(throws: StoreError.database) { try db.migrate(broken) }
            #expect(try db.scalar("PRAGMA user_version") == "4")
            #expect(try db.scalar("SELECT count(*) FROM sqlite_schema WHERE name='test_only'") == "0")
        }
        try seed()
        let store = try Coordinator(root: root)
        await expectFailure(.limit) { _ = try await store.admit(sample()) }
        await expectFailure(.limit) { _ = try await store.ingest([], project: .wsprrypi, after: 0) }
        let sequence = try await store.cursor(.wsprrypi)
        #expect(sequence == 0)
        _ = try await store.ingest([], project: .qrssmac, after: 0)
        let enabledSequence = try await store.cursor(.qrssmac)
        #expect(enabledSequence == 1)
        _ = try await store.admit(sample(project: .qrssmac))
    }
}

@Test func sqliteFullRollsBack() async throws {
    try await fixture { root in
        let vault = try Vault(root: root)
        let db = try vault.database()
        try db.migrate()
        let pages = try db.scalar("PRAGMA page_count")
        #expect(try db.scalar("PRAGMA max_page_count=\(pages)") == pages)
        #expect(throws: StoreError.limit) {
            try db.transaction {
                try db.run("UPDATE projects SET enabled=0")
                try db.run("CREATE TABLE room_needed(payload BLOB) STRICT")
            }
        }
        #expect(try db.scalar("SELECT sum(enabled) FROM projects") == "2")
        try db.validate()
    }
}

@Test func maintenanceUpgradeRollbackAndBackup() async throws {
    try await fixture { parent in
        let original = parent.appendingPathComponent("v2")
        let copy = parent.appendingPathComponent("restored")
        func seed() throws {
            let vault = try Vault(root: original)
            let db = try vault.database()
            let old = Array(Database.steps.prefix(2))
            try db.migrate(old)
            try db.run("INSERT INTO dropbox_pages VALUES('wsprrypi',7,1,'YQ==')")
            try db.run("INSERT INTO provider_cursors VALUES('wsprrypi',42)")
            try db.copy(to: Vault(root: copy, backupOf: vault.root).database(fresh: true))
            let broken = old + [Database.steps[2] + ["CREATE TABLE projects(x INTEGER)"]]
            #expect(throws: StoreError.database) { try db.migrate(broken) }
            #expect(try db.scalar("PRAGMA user_version") == "2")
            #expect(try db.scalar("SELECT count(*) FROM sqlite_schema WHERE name='retained'") == "0")
        }
        try seed()
        for location in [original, copy] {
            let store = try Coordinator(root: location)
            #expect(try await store.cursor(.wsprrypi) == 42)
            #expect(try await store.dropboxPage(.wsprrypi).generation == 7)
            #expect(try await store.maintenance(.wsprrypi).isEmpty)
        }
    }
}

@Test func archiveTransactionAndInterruptedBackup() async throws {
    try await fixture { parent in
        let root = parent.appendingPathComponent("reader")
        let artifact = UUID()
        let items = (0..<2).map { _ in Declaration(project: .wsprrypi, identity: UUID(), revision: 1, artifact: artifact, bytes: 4) }
        let data = Data([1,2,3,4])
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let change = MaintenanceChange(Data(), Data([1]))
        func seed() async throws {
            let store = try Coordinator(root:root)
            for item in items {
                let lease = try await store.claim(store.admit(item))
                try await store.finish(lease,data:data)
            }
            await expectFailure(.conflict) {
                try await store.saveMaintenance(.wsprrypi,generation:0,change:change,retaining:items,hashes:[hash,"bad"])
            }
            #expect(try await store.maintenance(.wsprrypi).isEmpty)
        }
        try await seed()
        func lowSpace() async throws {
            let store = try Coordinator(root:root,limits:Limits(reserve:Int64.max))
            await expectFailure(.limit) {
                try await store.saveMaintenance(.wsprrypi,generation:0,change:change,retaining:items,hashes:[hash,hash])
            }
        }
        try await lowSpace()
        let store = try Coordinator(root:root,now:{1},interrupt:{ if $0 == .written { throw StoreError.unavailable } })
        try await store.saveMaintenance(.wsprrypi,generation:0,change:change,retaining:items,hashes:[hash,hash])
        await expectFailure(.unavailable) { try await store.backup(to:parent.appendingPathComponent("partial")) }
        for item in items {
            let handle = try await store.openRetained(item)
            defer { try? handle.close() }
            #expect(try handle.readToEnd() == data)
        }
        let paths = try FileManager.default.contentsOfDirectory(at:root.appendingPathComponent("Incoming"),includingPropertiesForKeys:nil)
        for path in paths { try Data([4,3,2,1]).write(to:path) }
        await expectFailure(.conflict) { try await store.backup(to:parent.appendingPathComponent("corrupt")) }
    }
}

@Test func trashSavedPairAfterOriginalsDisappear() async throws {
    try await fixture { parent in
        let root = parent.appendingPathComponent("reader")
        let store = try Coordinator(root: root)
        let artifact = UUID()
        let items = (0..<2).map { _ in
            Declaration(project: .wsprrypi, identity: UUID(), revision: 1, artifact: artifact, bytes: 4)
        }
        let data = Data([1,2,3,4])
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        for item in items {
            let lease = try await store.claim(store.admit(item))
            try await store.finish(lease, data: data)
        }
        try await store.saveMaintenance(.wsprrypi, generation: 0, change: MaintenanceChange(Data(), Data([1])),
                                        retaining: items, hashes: [hash, hash])
        let change = MaintenanceChange(Data([1]), Data([2]))
        await expectFailure(.conflict) {
            try await store.trashRetained(items, generation: 0, change: change) { _ in throw StoreError.unavailable }
        }
        try await store.recordDropboxPage(.wsprrypi, after: 0, inventory: Data([1]), rebuilding: false, stale: items)
        let first = parent.appendingPathComponent("first")
        await expectFailure(.unavailable) {
            try await store.trashRetained(items, generation: 1, change: change) { source in
                if FileManager.default.fileExists(atPath: first.path) { throw StoreError.unavailable }
                try FileManager.default.moveItem(at: source, to: first)
                return first
            }
        }
        #expect(try await store.maintenance(.wsprrypi) == Data([1]))
        for item in items { try await store.openRetained(item).close() }
        try await store.trashRetained(items, generation: 1, change: change) { source in
            let destination = parent.appendingPathComponent(source.lastPathComponent)
            try FileManager.default.moveItem(at: source, to: destination)
            return destination
        }
        #expect(try await store.maintenance(.wsprrypi) == Data([2]))
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Incoming").path).isEmpty)
        for item in items {
            await #expect(throws: (any Error).self) { try await store.openRetained(item).close() }
        }
    }
}

@Test func registryUpgradeAndRollback() async throws {
    for version in 1...3 {
        try await fixture { root in
            func seed() throws {
                let vault = try Vault(root: root)
                let db = try vault.database()
                let old = Array(Database.steps.prefix(version))
                try db.migrate(old)
                try db.run("UPDATE projects SET enabled=0 WHERE id='qrssmac'")
                var interrupted = Database.steps
                interrupted[3].append("CREATE TABLE projects(x INTEGER)")
                #expect(throws: StoreError.database) { try db.migrate(interrupted) }
                #expect(try db.scalar("PRAGMA user_version") == String(version))
                try db.migrate()
                #expect(throws: StoreError.schema) { try db.migrate(old) }
                #expect(try db.scalar("SELECT enabled FROM projects WHERE id='qrssmac'") == "0")
            }
            try seed()
            let store = try Coordinator(root: root)
            func proposal(_ id: String, _ rev: Int, _ generation: Int) -> DefinitionRecord {
                DefinitionRecord(
                    id: id, revision: rev, label: id, bytes: Data("snapshot-\(rev)".utf8),
                    generation: generation, enabled: true)
            }
            try await store.applyDefinitions([proposal("weather", 1, 0)])
            try await store.applyDefinitions([proposal("weather", 1, 1)])
            await expectFailure(.conflict) {
                try await store.applyDefinitions([proposal("test", 1, 0), proposal("weather", 2, 0)])
            }
            #expect(try await store.definitions().map(\.id) == ["weather"])
            try await store.applyDefinitions([proposal("weather", 3, 1)])
            try await store.applyDefinitions([proposal("weather", 1, 2)], rollback: true)
            await expectFailure(.conflict) { try await store.applyDefinitions([proposal("weather", 2, 3)]) }
            #expect(try await store.definitions().first?.generation == 3)
        }
    }
}

@Test func blockedManualBackup() async throws {
    try await fixture { root in
        let store = try Coordinator(root: root.appendingPathComponent("source"))
        let data = Data("test".utf8)
        let item = sample()
        let id = try await store.admitManual(item, sha256: Data(SHA256.hash(data: data)))
        let lease = try await store.claim(id)
        try await store.finish(lease, data: data)
        try await store.quarantine(item)
        let copy = root.appendingPathComponent("backup")
        try await store.backup(to: copy)
        let restored = try Coordinator(root: copy)
        #expect(try await restored.snapshot(id).disposition == "quarantine")
        #expect(try Data(contentsOf: copy.appendingPathComponent("Incoming/" + lease.token.uuidString)) == data)
        await expectFailure(.invalidTransition) { _ = try await restored.openDownloaded(item) }
    }
}

@Test func conflictReplayAndDisable() async throws {
    try await fixture { root in
        let store = try Coordinator(root: root)
        let proposal = DefinitionRecord(
            id: "weather", revision: 1, label: "Weather",
            bytes: Data("v1".utf8), generation: 0, enabled: true)
        try await store.applyDefinitions([proposal])
        let uuid = UUID().uuidString.lowercased()
        let digest = String(repeating: "a", count: 64)
        let bytes = Data("first".utf8)
        let id = try await store.saveStandardZIP(
            bytes, project: "weather", generation: 1, uuid: uuid, receipt: digest, keyLabel: "test")
        await expectFailure(.conflict) {
            _ = try await store.saveStandardZIP(
                bytes, project: "weather", generation: 1, uuid: UUID().uuidString.lowercased(),
                receipt: digest, keyLabel: "test")
        }
        await expectFailure(.conflict) {
            _ = try await store.saveStandardZIP(
                Data("next".utf8), project: "weather", generation: 1, uuid: uuid,
                receipt: digest, keyLabel: "test")
        }
        #expect(try await store.conflicts("weather").count == 2)
        #expect(try await store.standardOriginal(id, project: "weather").0 == bytes)
        let records = try await store.definitions()
        let first = try #require(records.first)
        let prior = try await store.standardOriginal(id, project: "weather").2
        try await store.setStandardEnabled(first, enabled: false)
        await expectFailure(.invalidTransition) { _ = try await store.standardOriginal(id, project: "weather") }
        let disabled = try await store.definitions()
        let inactive = try #require(disabled.first)
        try await store.setStandardEnabled(inactive, enabled: true)
        for valid in [true, false] {
            await expectFailure(.invalidTransition) {
                try await store.recordStandardInspection(id, project: "weather", valid: valid, generation: prior)
            }
        }
        let current = try await store.standardOriginal(id, project: "weather").2
        try await store.recordStandardInspection(id, project: "weather", valid: true, generation: current)
        await expectFailure(.conflict) {
            _ = try await store.saveStandardZIP(
                bytes, project: "weather", generation: 1, uuid: uuid, receipt: digest, keyLabel: "test")
        }
    }
}

@Test func historicalManualBackup() async throws {
    try await fixture { root in
        let store = try Coordinator(root:root.appendingPathComponent("original"))
        let legacy = sample(project:.qrssmac)
        let id = try await store.admitManual(legacy)
        let lease = try await store.claim(id)
        try await store.finish(lease,data:Data("test".utf8))
        let backup = root.appendingPathComponent("backup")
        try await store.backupManualStore(to:backup)
        let copy = try Coordinator(root:backup)
        let history = try await copy.legacyHistory()
        #expect(history.map(\.id) == [id])
        let handle = try await copy.openDownloaded(legacy)
        defer { try? handle.close() }
        #expect(try handle.readToEnd() == Data("test".utf8))
    }
}

@Test func preservesPreUpgradeMetadata() async throws {
    for version in 1...3 {
        try await fixture { root in
            func seed() throws {
                let vault = try Vault(root:root)
                let db = try vault.database()
                try db.migrate(Array(Database.steps.prefix(version)))
                try db.run("UPDATE projects SET enabled=0 WHERE id='wsprrypi'")
            }
            try seed()
            let store = try Coordinator(root:root)
            let marker = URL(fileURLWithPath: root.path.hasPrefix("/var/") ? "/private" + root.path : root.path).appendingPathComponent("Database/before-v4-v\(version).sqlite")
            let old = try Database(marker)
            try old.validate()
            #expect(try old.scalar("PRAGMA user_version") == String(version))
            #expect(try old.scalar("SELECT enabled FROM projects WHERE id='wsprrypi'") == "0")
            #expect(try await store.definitions().isEmpty)
        }
    }
}

@Test func standardCapacityContention() async throws {
    try await fixture { root in
        let store = try Coordinator(root: root, limits: Limits(bytes: 6))
        let proposal = DefinitionRecord(id: "weather", revision: 1, label: "Weather",
                                        bytes: Data("v1".utf8), generation: 0, enabled: true)
        try await store.applyDefinitions([proposal])
        let id = try await store.saveStandardZIP(Data("first".utf8), project: "weather", generation: 1)
        await expectFailure(.limit) {
            _ = try await store.saveStandardZIP(Data("second".utf8), project: "weather", generation: 1,
                uuid: UUID().uuidString.lowercased(), receipt: String(repeating: "b", count: 64), keyLabel: "test")
        }
        #expect(try await store.standardCases(project: "weather").map(\.id) == [id])
        #expect(try await store.usage().reserved == 0)
        _ = try await store.saveStandardZIP(Data([1]), project: "weather", generation: 1)
        #expect(try await store.standardOriginal(id, project: "weather").0 == Data("first".utf8))
    }
}

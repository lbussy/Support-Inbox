import CryptoKit
import Foundation

public enum Project: String, Sendable, CaseIterable {
    case wsprrypi, qrssmac
    public var encryptedLimit: Int64 { (self == .wsprrypi ? 25 : 50) * 1024 * 1024 }
    /// Historical local pairs can predate the online admission policy.
    public var manualLimit: Int64 { self == .wsprrypi ? 128 * 1024 * 1024 : encryptedLimit }
    public var archive: String { self == .wsprrypi ? "tar.gz" : "zip" }
}

/// Local fixture identity in one fixed namespace. No provider secrets or operator text.
public struct Declaration: Sendable {
    public let project: Project
    public let identity: UUID
    public let revision: Int64
    public let artifact: UUID
    public let bytes: Int64

    public init(project: Project, identity: UUID, revision: Int64, artifact: UUID, bytes: Int64) {
        self.project = project
        self.identity = identity
        self.revision = revision
        self.artifact = artifact
        self.bytes = bytes
    }

    var key: [String] { [project.rawValue, identity.uuidString, String(revision)] }
}

public struct Lease: Sendable {
    public let submission: Int64
    let token: UUID
}

public struct Snapshot: Sendable, Equatable {
    public let transport: String
    public let disposition: String
    public let verification: String
    public let job: String
    public let failures: Int
    public let due: Int64
}

public struct Usage: Sendable {
    public let stored: Int64
    public let reserved: Int64
    public let outstanding: Int
    public let unmatchedFiles: Int
}

enum Checkpoint { case writing, written, moved, cursor }

public actor Coordinator {
    private let vault: Vault
    private var scratchBytes: Int64 = 0
    private let db: Database
    private let limits: Limits
    private let now: @Sendable () -> Int64
    private let interrupt: @Sendable (Checkpoint) throws -> Void

    public init(root: URL, limits: Limits = Limits()) throws {
        try self.init(root: root, limits: limits, now: { Int64(Date().timeIntervalSince1970) },
                      interrupt: { _ in })
    }

    init(root: URL, limits: Limits = Limits(), now: @escaping @Sendable () -> Int64,
         interrupt: @escaping @Sendable (Checkpoint) throws -> Void = { _ in }) throws {
        guard limits.bytes > 0, limits.reserve >= 0, (1...4096).contains(limits.outstanding)
        else { throw StoreError.limit }
        let vault = try Vault(root: root)
        let db = try vault.database()
        try vault.preserveBeforeMigration(db, reserve: limits.reserve)
        try db.migrate()
        try Self.recover(db, files: vault.inventory(), time: now())
        self.vault = vault
        self.db = db
        self.limits = limits
        self.now = now
        self.interrupt = interrupt
    }

    private static func event(_ db: Database, _ id: String, _ kind: String) throws {
        try db.run("INSERT INTO processing_events(submission,kind) VALUES (?,?)", [id, kind])
    }

    public func history() throws -> [String] {
        try db.run("SELECT kind FROM processing_events ORDER BY id DESC").map { $0[0] }
    }

    public func snapshot(_ id: Int64) throws -> Snapshot {
        let rows = try db.run("""
            SELECT transport,disposition,verification,state,failures,due
            FROM submissions JOIN processing_jobs ON id=submission WHERE id=?
            """, [String(id)])
        guard let row = rows.first, let failures = Int(row[4]), let due = Int64(row[5])
        else { throw StoreError.unavailable }
        return Snapshot(transport: row[0], disposition: row[1], verification: row[2],
                        job: row[3], failures: failures, due: due)
    }

    /// Bind a read to the original local admission and a still-current completed job.
    public func openDownloaded(_ item: Declaration) throws -> FileHandle {
        let rows = try db.run("""
            SELECT a.name FROM submissions s JOIN artifacts a ON a.submission=s.id
            JOIN processing_jobs j ON j.submission=s.id JOIN projects p ON p.id=s.project
            WHERE s.project=? AND identity=? AND revision=? AND artifact=? AND bytes=?
            AND p.enabled=1 AND s.transport='downloaded' AND s.disposition='open'
            AND j.state='done' AND a.phase='present'
            AND NOT EXISTS (SELECT 1 FROM dropbox_pages WHERE project=s.project AND rebuilding=1)
            """, item.key + [item.artifact.uuidString, String(item.bytes)])
        guard rows.count == 1 else { throw StoreError.invalidTransition }
        return try vault.openIncoming(rows[0][0], size: item.bytes)
    }

    /// Reserve one anonymous working copy across all verifiers sharing this store.
    public func withCiphertextSnapshot<T: Sendable>(
        for item: Declaration, perform: @Sendable (FileHandle) async throws -> T
    ) async throws -> T {
        guard scratchBytes == 0, (1...item.project.manualLimit).contains(item.bytes) else { throw StoreError.limit }
        try openDownloaded(item).close()
        try checkCapacity(additional: item.bytes)
        let handle = try vault.scratch()
        scratchBytes = item.bytes
        defer {
            try? handle.close()
            scratchBytes = 0
        }
        return try await perform(handle)
    }

    public func usage() throws -> Usage {
        let files = try vault.inventory()
        var stored: Int64 = 0
        for length in files.values {
            guard length >= 0, stored <= Int64.max - length else { throw StoreError.limit }
            stored += length
        }
        let active = try db.run("""
            SELECT count(*),coalesce(sum(bytes),0) FROM submissions JOIN processing_jobs
            ON id=submission WHERE state IN ('queued','running','retry')
            """)[0]
        guard let count = Int(active[0]), let reserved = Int64(active[1]) else { throw StoreError.database }
        var known = Set<String>()
        for row in try db.run("SELECT name,phase FROM artifacts") {
            known.insert("Incoming/" + row[0])
            if row[1] != "present" { known.insert("Staging/" + row[0]) }
        }
        let unknown = files.keys.filter { !known.contains($0) }
        guard reserved <= Int64.max - scratchBytes else { throw StoreError.limit }
        return Usage(stored: stored, reserved: reserved + scratchBytes, outstanding: count, unmatchedFiles: unknown.count)
    }

    private func checkCapacity(additional: Int64) throws {
        let balance = try usage()
        let space = try vault.space()
        guard balance.stored <= limits.bytes, balance.reserved <= limits.bytes - balance.stored,
              additional <= limits.bytes - balance.stored - balance.reserved,
              space >= limits.reserve, balance.reserved <= space - limits.reserve,
              additional <= space - limits.reserve - balance.reserved,
              additional == 0 || balance.outstanding < limits.outstanding
        else { throw StoreError.limit }
    }

    public func admit(_ item: Declaration) throws -> Int64 {
        try db.transaction { try insert(item) }
    }

    /// Only for explicit offline imports. Discovery and authorization retain their smaller ceilings.
    public func admitManual(_ item: Declaration, sha256: Data? = nil) throws -> Int64 {
        try db.transaction {
            let id = try insert(item, manual: true)
            if let sha256 {
                guard sha256.count == 32 else { throw StoreError.conflict }
                let digest = sha256.base64EncodedString()
                try db.run("INSERT OR IGNORE INTO manual_originals VALUES (?,?)", [String(id), digest])
                guard try db.scalar("SELECT digest FROM manual_originals WHERE submission=?", [String(id)]) == digest
                else { throw StoreError.conflict }
            }
            return id
        }
    }

    /// One dedicated intake store per account. The checkpoint holds only bounded provider metadata.
    public func dropboxPage(_ project: Project) throws -> (generation: Int64, inventory: Data) {
        guard let row = try db.run("SELECT generation,inventory FROM dropbox_pages WHERE project=?",
                                   [project.rawValue]).first else { return (0, Data()) }
        guard let generation = Int64(row[0]), let data = Data(base64Encoded: row[1]),
              data.count <= 2 * 1024 * 1024 else { throw StoreError.schema }
        return (generation, data)
    }

    public func recordDropboxPage(_ project: Project, after: Int64, inventory: Data,
                                  rebuilding: Bool, stale: [Declaration], maintenance: MaintenanceChange? = nil) throws {
        guard after >= 0, after < Int64.max, !inventory.isEmpty, inventory.count <= 2 * 1024 * 1024,
              stale.count <= 2048 else { throw StoreError.limit }
        try db.transaction {
            guard try dropboxPage(project).generation == after,
                  try db.scalar("SELECT enabled FROM projects WHERE id=?", [project.rawValue]) == "1"
            else { throw StoreError.conflict }
            if let maintenance { try replace(project, maintenance) }
            for item in stale {
                guard item.project == project else { throw StoreError.conflict }
                if let row = try db.run("""
                    SELECT id FROM submissions WHERE project=? AND identity=? AND revision=? AND artifact=?
                    AND bytes=? AND disposition='open'
                    """, item.key + [item.artifact.uuidString, String(item.bytes)]).first {
                    try Self.block(db, id: row[0], reason: "stale")
                }
            }
            try db.run("""
                INSERT INTO dropbox_pages VALUES(?,?,?,?)
                ON CONFLICT(project) DO UPDATE SET generation=excluded.generation,
                inventory=excluded.inventory,rebuilding=excluded.rebuilding
                """, [project.rawValue, String(after + 1), rebuilding ? "1" : "0", inventory.base64EncodedString()])
            try interrupt(.cursor)
        }
    }

    /// Synthetic page sequence. This does not interpret or store an OAuth credential.
    public func ingest(_ items: [Declaration], project: Project, after sequence: Int64) throws -> [Int64] {
        guard items.count <= 256, sequence >= 0, sequence < Int64.max,
              items.allSatisfy({ $0.project == project }) else { throw StoreError.conflict }
        return try db.transaction {
            guard try db.scalar("SELECT enabled FROM projects WHERE id=?", [project.rawValue]) == "1"
            else { throw StoreError.limit }
            guard try cursor(project) == sequence else { throw StoreError.conflict }
            let ids = try items.map { try insert($0) }
            try db.run("INSERT OR REPLACE INTO provider_cursors VALUES (?,?)",
                       [project.rawValue, String(sequence + 1)])
            return ids
        }
    }

    public func cursor(_ project: Project) throws -> Int64 {
        let value = try db.scalar("SELECT coalesce((SELECT sequence FROM provider_cursors WHERE project=?),0)",
                                  [project.rawValue])
        guard let sequence = Int64(value) else { throw StoreError.database }
        return sequence
    }

    private func insert(_ item: Declaration, manual: Bool = false) throws -> Int64 {
        let maximum = manual ? item.project.manualLimit : item.project.encryptedLimit
        guard item.revision > 0, (1...maximum).contains(item.bytes),
              try db.scalar("SELECT enabled FROM projects WHERE id=?", [item.project.rawValue]) == "1"
        else { throw StoreError.limit }
        let key = item.key
        let previous = try db.run("""
            SELECT id,revision,artifact,bytes FROM submissions
            WHERE project=? AND identity=? ORDER BY revision DESC LIMIT 1
            """, Array(key.prefix(2))).first
        if let previous {
            guard let revision = Int64(previous[1]), let id = Int64(previous[0]),
                  revision <= item.revision else { throw StoreError.conflict }
            if revision == item.revision {
                guard previous[2] == item.artifact.uuidString, previous[3] == String(item.bytes)
                else { throw StoreError.conflict }
                return id
            }
            try Self.block(db, id: previous[0], reason: "stale")
        }
        try checkCapacity(additional: item.bytes)
        try db.run("INSERT INTO submissions(project,identity,revision,artifact,bytes) VALUES (?,?,?,?,?)",
                   key + [item.artifact.uuidString, String(item.bytes)])
        let id = try db.scalar("SELECT last_insert_rowid()")
        try db.run("INSERT INTO processing_jobs(submission,state) VALUES (?,'queued')", [id])
        try Self.event(db, id, "queued")
        guard let result = Int64(id) else { throw StoreError.database }
        return result
    }

    /// Read-only restart lookup. Claim rechecks eligibility before issuing a lease.
    public func dueJobs(for project: Project) throws -> [Int64] {
        let rows = try db.run("""
            SELECT s.id FROM submissions s JOIN processing_jobs j ON s.id=j.submission
            JOIN projects p ON p.id=s.project
            WHERE p.id=? AND p.enabled=1 AND s.disposition='open' AND s.transport='ready'
              AND j.state IN ('queued','retry') AND j.due<=?
            ORDER BY j.due,s.id LIMIT 128
            """, [project.rawValue, String(now())])
        return try rows.map {
            guard let id = Int64($0[0]) else { throw StoreError.database }
            return id
        }
    }

    public func claim(_ id: Int64) throws -> Lease {
        try db.transaction {
            let state = try snapshot(id)
            guard ["queued", "retry"].contains(state.job), state.due <= now(),
                  state.transport == "ready", state.disposition == "open",
                  try db.scalar("SELECT enabled FROM projects WHERE id=(SELECT project FROM submissions WHERE id=?)",
                                [String(id)]) == "1"
            else { throw StoreError.invalidTransition }
            try checkCapacity(additional: 0)
            let token = UUID()
            try db.run("UPDATE processing_jobs SET state='running',owner=? WHERE submission=?",
                       [token.uuidString, String(id)])
            try db.run("UPDATE submissions SET transport='downloading' WHERE id=?", [String(id)])
            try db.run("INSERT INTO artifacts VALUES (?,?,'writing')", [String(id), token.uuidString])
            try Self.event(db, String(id), "claimed")
            return Lease(submission: id, token: token)
        }
    }

    private func expected(_ lease: Lease) throws -> Int64 {
        let rows = try db.run("""
            SELECT bytes FROM submissions s JOIN processing_jobs j ON s.id=j.submission
            JOIN artifacts a ON a.submission=s.id AND a.name=j.owner
            WHERE s.id=? AND j.owner=? AND state='running' AND phase='writing'
            AND transport='downloading' AND disposition='open'
            """, [String(lease.submission), lease.token.uuidString])
        guard let row = rows.first, let length = Int64(row[0]) else { throw StoreError.invalidTransition }
        return length
    }

    public func finish(_ lease: Lease, data: Data) throws {
        guard try expected(lease) == data.count else { throw StoreError.conflict }
        try checkCapacity(additional: 0)
        try vault.write(data, name: lease.token.uuidString, interrupt: interrupt)
        try db.transaction {
            _ = try expected(lease)
            let key = [String(lease.submission)]
            try db.run("UPDATE artifacts SET phase='present' WHERE submission=?", key)
            try db.run("UPDATE submissions SET transport='downloaded' WHERE id=?", key)
            try db.run("UPDATE processing_jobs SET state='done',owner=NULL WHERE submission=?", key)
            try Self.event(db, key[0], "downloaded")
        }
    }

    /// A paused provider has not supplied bytes. Preserve the reservation and the file retry allowance.
    public func pause(_ lease: Lease) throws {
        try db.transaction {
            _ = try expected(lease)
            let files = try vault.inventory()
            let name = lease.token.uuidString
            guard files["Staging/" + name] == nil, files["Incoming/" + name] == nil
            else { throw StoreError.invalidTransition }
            let key = [String(lease.submission)]
            try db.run("DELETE FROM artifacts WHERE submission=?", key)
            try db.run("UPDATE submissions SET transport='ready' WHERE id=?", key)
            try db.run("UPDATE processing_jobs SET state='queued',owner=NULL WHERE submission=?", key)
            try Self.event(db, key[0], "queued")
        }
    }

    public func fail(_ lease: Lease) throws {
        try db.transaction {
            _ = try expected(lease)
            try Self.interrupted(db, id: String(lease.submission), name: lease.token.uuidString,
                                 files: vault.inventory(), time: now())
        }
    }

    /// Block only this exact downloaded revision. Keep its original bytes for explicit review.
    public func quarantine(_ item: Declaration) throws {
        try db.transaction {
            let rows = try db.run("""
                SELECT id FROM submissions WHERE project=? AND identity=? AND revision=? AND artifact=?
                AND bytes=? AND disposition='open' AND transport='downloaded'
                """, item.key + [item.artifact.uuidString, String(item.bytes)])
            guard rows.count == 1 else { throw StoreError.invalidTransition }
            try Self.block(db, id: rows[0][0], reason: "quarantine")
        }
    }

    private static func block(_ db: Database, id: String, reason: String) throws {
        try db.run("UPDATE submissions SET disposition=? WHERE id=?", [reason, id])
        try db.run("UPDATE processing_jobs SET state='blocked',owner=NULL WHERE submission=?", [id])
        try db.run("UPDATE artifacts SET phase='uncertain' WHERE submission=?", [id])
        try event(db, id, reason)
    }

    private static func interrupted(_ db: Database, id: String, name: String,
                                    files: [String: Int64], time: Int64) throws {
        if files["Staging/" + name] != nil || files["Incoming/" + name] != nil {
            try block(db, id: id, reason: "quarantine")
            return
        }
        let value = try db.scalar("SELECT failures FROM processing_jobs WHERE submission=?", [id])
        guard let attempts = Int(value), attempts < 4, time <= Int64.max - 120 else { throw StoreError.schema }
        let delay: Int64 = [15, 30, 60, 0][attempts]
        try db.run("DELETE FROM artifacts WHERE submission=?", [id])
        try db.run("UPDATE submissions SET transport='ready' WHERE id=?", [id])
        try db.run("UPDATE processing_jobs SET state='retry',owner=NULL,failures=?,due=? WHERE submission=?",
                   [String(attempts + 1), String(time + delay), id])
        if attempts == 3 {
            try block(db, id: id, reason: "review")
        } else {
            try event(db, id, "retry")
        }
    }

    private static func recover(_ db: Database, files: [String: Int64], time: Int64) throws {
        try db.transaction {
            let rows = try db.run("""
                SELECT j.submission,j.state,coalesce(a.name,''),s.bytes,coalesce(j.owner,''),
                       s.transport,s.disposition,coalesce(a.phase,'')
                FROM processing_jobs j JOIN submissions s ON j.submission=s.id
                LEFT JOIN artifacts a ON a.submission=s.id WHERE j.state IN ('running','done')
                """)
            for row in rows {
                let name = row[2]
                guard UUID(uuidString: name)?.uuidString == name, row[6] == "open" else { throw StoreError.schema }
                if row[1] == "running" {
                    guard row[4] == name, row[5] == "downloading", row[7] == "writing"
                    else { throw StoreError.schema }
                    try interrupted(db, id: row[0], name: name, files: files, time: time)
                } else if files["Incoming/" + name] != Int64(row[3]) || files["Staging/" + name] != nil
                            || row[5] != "downloaded" || row[7] != "present" {
                    try block(db, id: row[0], reason: "quarantine")
                }
            }
        }
    }

    /// Metadata and retained-file backup. Restoration requires a separate private root and artifact reconciliation.
    public func backup(to destination: URL) throws {
        _ = try vault.inventory()
        let target = try Vault(root: destination, backupOf: vault.root)
        let output = try target.database(fresh: true)
        for row in try db.run("""
            SELECT name,bytes,digest,project,0 FROM retained JOIN artifacts USING(submission) JOIN submissions ON id=submission
            UNION ALL
            SELECT name,bytes,digest,project,1 FROM manual_originals JOIN artifacts USING(submission)
            JOIN submissions ON id=submission WHERE transport='downloaded' AND submission NOT IN (SELECT submission FROM retained)
            """) {
            let project = Project(rawValue: row[3])
            guard project != nil || row[4] == "1",
                  let size = Int64(row[1]), size > 0,
                  size <= (row[4] == "1" ? (project?.manualLimit ?? 8454144) : Project.wsprrypi.encryptedLimit),
                  try target.space() >= limits.reserve, try target.space() - limits.reserve >= size else { throw StoreError.limit }
            let bytes = try retainedBytes(vault.openIncoming(row[0], size: size), size: size)
            guard Data(SHA256.hash(data: bytes)).base64EncodedString() == row[2] else { throw StoreError.conflict }
            try target.write(bytes, name: row[0], interrupt: interrupt)
        }
        guard try definitions().count == Int(db.scalar("SELECT count(*) FROM active_definitions")) else { throw StoreError.schema }
        for project in try definitions() {
            _ = try revisions(project.id)
            _ = try artwork(project.id)
        }
        try db.copy(to: output)
        try output.transaction {
            try output.run("UPDATE installation SET token=hex(randomblob(16))")
            try output.run("DELETE FROM project_setup")
            try output.run("DELETE FROM pending_keys")
            try output.validate()
        }
    }
}

public struct MaintenanceChange: Sendable {
    let before, after: Data
    public init(_ before: Data, _ after: Data) {
        self.before = before
        self.after = after
    }
}

extension Coordinator {
    public func maintenance(_ project: Project) throws -> Data {
        guard let row = try db.run("SELECT body FROM maintenance WHERE project=?", [project.rawValue]).first else {
            return Data()
        }
        guard let data = Data(base64Encoded: row[0]) else { throw StoreError.schema }
        return data
    }

    private func replace(_ project: Project, _ change: MaintenanceChange) throws {
        guard try maintenance(project) == change.before, !change.after.isEmpty else { throw StoreError.conflict }
        try db.run(
            "INSERT INTO maintenance VALUES(?,?) ON CONFLICT(project) DO UPDATE SET body=excluded.body",
            [project.rawValue, change.after.base64EncodedString()])
    }

    private func retainedBytes(_ file: FileHandle, size: Int64, close: Bool = true) throws -> Data {
        defer { if close { try? file.close() } }
        var bytes = Data()
        while let chunk = try file.read(upToCount: 65536), !chunk.isEmpty {
            try Task.checkCancellation()
            guard bytes.count + chunk.count <= size else { throw StoreError.conflict }
            bytes.append(chunk)
        }
        guard bytes.count == size else { throw StoreError.unavailable }
        return bytes
    }

    public func saveMaintenance(
        _ project: Project, generation: Int64, change: MaintenanceChange,
        retaining items: [Declaration] = [], hashes: [String] = []
    ) throws {
        try db.transaction {
            guard try dropboxPage(project).generation == generation else { throw StoreError.conflict }
            if !items.isEmpty {
                guard items.count == 2, hashes.count == 2, items[0].identity != items[1].identity,
                    items[0].artifact == items[1].artifact
                else { throw StoreError.conflict }
                try checkCapacity(additional: 0)
                for (item, expected) in zip(items, hashes) {
                    guard item.project == project else { throw StoreError.conflict }
                    let bytes = try retainedBytes(openDownloaded(item), size: item.bytes)
                    let digest = SHA256.hash(data: bytes)
                    guard digest.map({ String(format: "%02x", $0) }).joined() == expected else { throw StoreError.conflict }
                    try db.run(
                        "INSERT INTO retained SELECT id,? FROM submissions WHERE project=? AND identity=? AND revision=?",
                        [Data(digest).base64EncodedString()] + item.key)
                }
            }
            try replace(project, change)
        }
    }

    /// Remove only the exact two retained artifacts. A failed move or commit rolls
    /// back the catalog and attempts to put already moved files back without overwriting.
    public func trashRetained(_ items: [Declaration], generation: Int64, change: MaintenanceChange) throws {
        try trashRetained(items, generation: generation, change: change) { url in
            var result: NSURL?
            try FileManager.default.trashItem(at: url, resultingItemURL: &result)
            guard let result else { throw StoreError.unavailable }
            return result as URL
        }
    }

    func trashRetained(_ items: [Declaration], generation: Int64, change: MaintenanceChange,
                       move: @Sendable (URL) throws -> URL) throws {
        guard items.count == 2, items[0].identity != items[1].identity,
              items[0].artifact == items[1].artifact, items[0].revision == items[1].revision,
              items.allSatisfy({ $0.project == .wsprrypi }) else { throw StoreError.conflict }
        var moved = [(URL, URL)]()
        do {
            try db.transaction {
                guard try dropboxPage(.wsprrypi).generation == generation else { throw StoreError.conflict }
                try replace(.wsprrypi, change)
                var files = [(String, Int64, Data)]()
                for item in items {
                    let rows = try db.run("""
                        SELECT s.id,a.name,r.digest FROM submissions s
                        JOIN artifacts a ON a.submission=s.id JOIN retained r ON r.submission=s.id
                        WHERE s.project=? AND identity=? AND revision=? AND artifact=? AND bytes=?
                        AND s.transport='downloaded' AND s.disposition='stale' AND a.phase='uncertain'
                        """, item.key + [item.artifact.uuidString, String(item.bytes)])
                    guard rows.count == 1, let digest = Data(base64Encoded: rows[0][2]) else { throw StoreError.conflict }
                    files.append((rows[0][1], item.bytes, digest))
                    for table in ["retained", "processing_events", "processing_jobs", "artifacts"] {
                        try db.run("DELETE FROM \(table) WHERE submission=?", [rows[0][0]])
                    }
                    try db.run("DELETE FROM submissions WHERE id=?", [rows[0][0]])
                }
                for (name, size, digest) in files {
                    let file = try vault.openIncoming(name, size: size)
                    defer { try? file.close() }
                    let bytes = try retainedBytes(file, size: size, close: false)
                    guard Data(SHA256.hash(data: bytes)) == digest else { throw StoreError.conflict }
                    let url = try vault.checkedIncomingURL(name, matching: file)
                    moved.append((try move(url), url))
                }
            }
        } catch {
            for (source, destination) in moved.reversed() {
                try? FileManager.default.moveItem(at: source, to: destination)
            }
            throw error
        }
    }

    public func openRetained(_ item: Declaration) throws -> FileHandle {
        let name = try db.scalar(
            """
            SELECT name FROM submissions s JOIN retained r ON r.submission=s.id
            JOIN artifacts a ON a.submission=s.id JOIN projects p ON p.id=s.project
            WHERE s.project=? AND identity=? AND revision=? AND artifact=? AND bytes=?
            AND p.enabled=1 AND transport='downloaded' AND disposition IN ('open','stale')
            """, item.key + [item.artifact.uuidString, String(item.bytes)])
        return try vault.openIncoming(name, size: item.bytes)
    }

    public func reconciliationCount() throws -> Int {
        try vault.inventory().keys.filter { $0.hasPrefix("Staging/") }.count
    }

    public func operation(_ token: UUID) throws -> Data {
        guard let row = try db.run("SELECT body FROM maintenance_operations WHERE token=?", [token.uuidString]).first
        else { return Data() }
        guard let data = Data(base64Encoded: row[0]) else { throw StoreError.schema }
        return data
    }

    public func journal(_ token: UUID, change: MaintenanceChange) throws {
        try db.transaction {
            guard try operation(token) == change.before else { throw StoreError.conflict }
            try db.run(
                "INSERT INTO maintenance_operations VALUES(?,?) ON CONFLICT(token) DO UPDATE SET body=excluded.body",
                [token.uuidString, change.after.base64EncodedString()])
        }
    }
}

extension Coordinator {
    public func operationRecords() throws -> [Data] {
        try db.run("SELECT body FROM maintenance_operations").map {
            guard let bytes = Data(base64Encoded: $0[0]) else { throw StoreError.schema }
            return bytes
        }
    }
}

public struct DefinitionRecord: Sendable {
    public let id: String
    public let revision: Int
    public let label: String
    public let bytes: Data
    public let generation: Int
    public let enabled: Bool

    public init(id: String, revision: Int, label: String, bytes: Data, generation: Int, enabled: Bool) {
        self.id = id
        self.revision = revision
        self.label = label
        self.bytes = bytes
        self.generation = generation
        self.enabled = enabled
    }

    public var digest: String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }
}

extension Coordinator {
    public func definitions() throws -> [DefinitionRecord] {
        try db.run(
            """
            SELECT project,revision,label,body,generation,enabled,digest
            FROM active_definitions JOIN definitions USING(project,revision)
            JOIN projects ON projects.id=project ORDER BY project
            """
        ).compactMap { row in
            guard let revision = Int(row[1]), let generation = Int(row[4]) else { throw StoreError.schema }
            let record = DefinitionRecord(
                id: row[0], revision: revision, label: row[2],
                bytes: Data(row[3].utf8), generation: generation, enabled: row[5] == "1")
            guard record.digest == row[6] else { return nil }
            return record
        }
    }

    /// The security layer validates the complete definition and sample before calling this transaction.
    public func applyDefinitions(
        _ changes: [DefinitionRecord], rollback: Bool = false, branding: ArtworkRecord? = nil,
        expectedGenerations: [String: Int]? = nil
    ) throws {
        guard changes.count <= 64, Set(changes.map(\.id)).count == changes.count else {
            throw StoreError.conflict
        }
        try db.transaction {
            let installed = try definitions()
            if let expectedGenerations,
                Dictionary(uniqueKeysWithValues: installed.map { ($0.id, $0.generation) }) != expectedGenerations
            { throw StoreError.conflict }
            guard installed.count == Int(try db.scalar("SELECT count(*) FROM active_definitions")) else {
                throw StoreError.schema
            }
            for change in changes {
                try Task.checkCancellation()
                let id = change.id
                guard id.wholeMatch(of: /[a-z][a-z0-9-]{0,47}/) != nil, Project(rawValue: id) == nil,
                    (1...64).contains(change.label.utf8.count), change.bytes.count <= 262144,
                    let body = String(data: change.bytes, encoding: .utf8)
                else { throw StoreError.conflict }
                let revision = String(change.revision)
                let current = try db.run(
                    "SELECT generation,revision FROM active_definitions WHERE project=?", [id]
                ).first
                guard (current?[0] ?? "0") == String(change.generation) else { throw StoreError.conflict }
                let retained = try db.run(
                    "SELECT digest,body FROM definitions WHERE project=? AND revision=?", [id, revision]
                ).first
                if let retained {
                    guard retained[0] == change.digest, Data(retained[1].utf8) == change.bytes else {
                        throw StoreError.conflict
                    }
                    if current?[1] == revision { continue }
                    guard rollback else { throw StoreError.conflict }
                } else {
                    guard !rollback,
                        try db.scalar(
                            "SELECT count(*) FROM definitions WHERE project=? AND revision>=?", [id, revision])
                            == "0"
                    else { throw StoreError.conflict }
                    if current == nil { try db.run("INSERT INTO projects VALUES (?,1)", [id]) }
                    try db.run("INSERT INTO definitions VALUES (?,?,?,?)", [id, revision, body, change.digest])
                }
                try db.run(
                    """
                    INSERT INTO active_definitions VALUES (?,?,?,1)
                    ON CONFLICT(project) DO UPDATE SET revision=excluded.revision,label=excluded.label,generation=generation+1
                    """, [id, revision, change.label])
            }
            let labels = try db.run("SELECT project,label FROM active_definitions")
            var owners = [String: String]()
            for row in labels {
                for value in row {
                    let name = value.lowercased().filter { $0.isLetter || $0.isNumber }
                    if let other = owners.updateValue(row[0], forKey: name), other != row[0] {
                        throw StoreError.conflict
                    }
                }
            }
            if let branding {
                let current = try artwork(branding.id)
                guard (current?.generation ?? 0) == branding.generation,
                    branding.pixels.count <= 3_000_000
                else { throw StoreError.conflict }
                try db.run(
                    """
                    INSERT INTO branding VALUES (?,1,?,?) ON CONFLICT(project) DO UPDATE SET
                    generation=generation+1,pixels=excluded.pixels,digest=excluded.digest
                    """, [branding.id, branding.pixels.base64EncodedString(), branding.digest])
            }
            guard try Int(db.scalar("SELECT count(*) FROM active_definitions")) ?? 65 <= 64 else {
                throw StoreError.limit
            }
            try Task.checkCancellation()
        }
    }
}

public struct StandardCase: Identifiable, Sendable {
    public let id: Int64
    public let project: String
    public let revision: Int
    public let created: Date
    public let outcome: String
    public let uuid: String
    public let receipt: String
    public let keyLabel: String
    public let recipient: String
}

extension Coordinator {
    public func standardCases(project: String) throws -> [StandardCase] {
        try db.run(
            """
            SELECT submission,c.project,c.revision,created,
                CASE WHEN disposition='open' THEN outcome ELSE 'blocked' END,coalesce(uuid,''),coalesce(receipt,''),coalesce(key_label,''),coalesce(recipient,'')
            FROM standard_cases c JOIN submissions s ON s.id=c.submission AND s.project=c.project
            WHERE c.project=? ORDER BY submission DESC LIMIT 500
            """, [project]
        ).map { row in
            guard let id = Int64(row[0]), let revision = Int(row[2]), let date = Double(row[3])
            else { throw StoreError.schema }
            return StandardCase(
                id: id, project: row[1], revision: revision,
                created: Date(timeIntervalSince1970: date), outcome: row[4], uuid: row[5], receipt: row[6],
                keyLabel: row[7], recipient: row[8])
        }
    }

    public func saveStandardZIP(
        _ bytes: Data, project: String, generation: Int,
        uuid: String = "", receipt: String = "", keyLabel: String = "", recipient: String = ""
    ) throws -> Int64 {
        try admitStandardZIP(bytes, project: project, generation: generation, uuid: uuid,
                             receipt: receipt, keyLabel: keyLabel, recipient: recipient).id
    }

    public func admitStandardZIP(
        _ bytes: Data, project: String, generation: Int,
        uuid: String = "", receipt: String = "", keyLabel: String = "", recipient: String = ""
    ) throws -> (id: Int64, becameReady: Bool) {
        guard (1...(uuid.isEmpty ? 8_388_608 : 8_454_144)).contains(bytes.count) else { throw StoreError.limit }
        let digest = Data(SHA256.hash(data: bytes)).base64EncodedString()
        let id: Int64 = try db.transaction {
            try Task.checkCancellation()
            guard
                let active = try db.run(
                    """
                    SELECT revision FROM active_definitions JOIN projects ON id=project
                    WHERE project=? AND enabled=1 AND generation=?
                    """, [project, String(generation)]
                ).first
            else { throw StoreError.conflict }
            func conflict() throws -> Int64 {
                guard !uuid.isEmpty, uuid.utf8.count == 36, receipt.utf8.count == 64 else {
                    throw StoreError.conflict
                }
                try db.run(
                    """
                    INSERT OR IGNORE INTO pair_conflicts SELECT ?,?,?,?
                    WHERE (SELECT count(*) FROM pair_conflicts WHERE project=?)<128
                    """, [project, uuid, receipt, digest, project])
                return -1
            }
            if let old = try db.run(
                """
                SELECT id,coalesce(uuid,''),coalesce(receipt,''),coalesce(key_label,''),coalesce(recipient,'') FROM submissions s
                JOIN standard_cases c ON s.id=c.submission WHERE s.project=? AND identity=?
                """, [project, digest]
            ).first, let id = Int64(old[0]) {
                guard Array(old.dropFirst()) == [uuid, receipt, keyLabel, recipient] else {
                    return try conflict()
                }
                return id
            }
            if !uuid.isEmpty,
                try db.scalar(
                    "SELECT count(*) FROM standard_cases WHERE project=? AND uuid=?", [project, uuid]) != "0"
            {
                return try conflict()
            }
            try checkCapacity(additional: Int64(bytes.count))
            try db.run(
                "INSERT INTO submissions(project,identity,revision,artifact,bytes) VALUES (?,?,1,?,?)",
                [project, digest, UUID().uuidString, String(bytes.count)])
            let key = try db.scalar("SELECT last_insert_rowid()")
            try db.run("INSERT INTO manual_originals VALUES (?,?)", [key, digest])
            try db.run(
                "INSERT INTO standard_cases(submission,project,revision) VALUES (?,?,?)",
                [key, project, active[0]])
            if !uuid.isEmpty {
                guard UUID(uuidString: uuid)?.uuidString.lowercased() == uuid, receipt.utf8.count == 64,
                    (1...64).contains(keyLabel.utf8.count)
                else { throw StoreError.conflict }
                try db.run(
                    "UPDATE standard_cases SET uuid=?,receipt=?,key_label=?,recipient=? WHERE submission=?",
                    [uuid, receipt, keyLabel, recipient, key])
            }
            try db.run("INSERT INTO processing_jobs(submission,state) VALUES (?,'queued')", [key])
            try Self.event(db, key, "queued")
            guard let id = Int64(key) else { throw StoreError.schema }
            return id
        }
        guard id > 0 else { throw StoreError.conflict }
        let state = try snapshot(id)
        guard state.disposition == "open" else { throw StoreError.invalidTransition }
        if state.job != "done" {
            let lease = try claim(id)
            do { try finish(lease, data: bytes) } catch {
                try fail(lease)
                throw error
            }
        }
        return (id, state.job != "done")
    }

    public func standardOriginal(_ id: Int64, project: String) throws -> (Data, Data, String) {
        guard
            let row = try db.run(
                """
                SELECT name,bytes,m.digest,d.body,d.digest,a.generation FROM standard_cases c
                JOIN active_definitions a ON a.project=c.project
                JOIN manual_originals m USING(submission) JOIN artifacts USING(submission)
                JOIN submissions s ON s.id=c.submission AND s.project=c.project
                JOIN definitions d ON d.project=c.project AND d.revision=c.revision
                JOIN projects p ON p.id=c.project
                WHERE c.submission=? AND c.project=? AND enabled=1 AND disposition='open'
                AND transport='downloaded' AND phase='present' AND outcome!='blocked'
                """, [String(id), project]
            ).first, let size = Int64(row[1]), (1...8_454_144).contains(size)
        else { throw StoreError.invalidTransition }
        let bytes = try retainedBytes(vault.openIncoming(row[0], size: size), size: size)
        let definition = Data(row[3].utf8)
        guard Data(SHA256.hash(data: bytes)).base64EncodedString() == row[2],
            SHA256.hash(data: definition).map({ String(format: "%02x", $0) }).joined() == row[4]
        else { throw StoreError.conflict }
        return (bytes, definition, row[5])
    }

    public func checkReview(_ project: String, generation: String) throws {
        guard try db.scalar("SELECT generation FROM active_definitions WHERE project=?", [project]) == generation
        else { throw StoreError.invalidTransition }
    }

    public func recordStandardInspection(_ id: Int64, project: String, valid: Bool, generation: String) throws {
        try db.transaction {
            try checkReview(project, generation: generation)
            guard
                try db.scalar(
                    """
                    SELECT count(*) FROM standard_cases c JOIN submissions s ON s.id=c.submission
                    JOIN projects p ON p.id=c.project WHERE c.submission=? AND c.project=? AND s.project=c.project
                    AND enabled=1 AND disposition='open' AND transport='downloaded' AND outcome!='blocked'
                    """, [String(id), project]) == "1"
            else { throw StoreError.invalidTransition }
            if !valid { try Self.block(db, id: String(id), reason: "quarantine") }
            try db.run(
                "UPDATE standard_cases SET outcome=? WHERE submission=?",
                [valid ? "inspected" : "blocked", String(id)])
        }
    }
}

extension Coordinator {
    public func withStandardCiphertext<T: Sendable>(
        size: Int64, perform: @Sendable (FileHandle) async throws -> T
    ) async throws -> T {
        guard scratchBytes == 0, (1...8_454_144).contains(size) else { throw StoreError.limit }
        try checkCapacity(additional: size)
        let handle = try vault.scratch()
        scratchBytes = size
        defer {
            try? handle.close()
            scratchBytes = 0
        }
        return try await perform(handle)
    }
}

public struct ArtworkRecord: Sendable {
    public let id: String
    public let generation: Int
    public let pixels: Data
    public var digest: String { Data(SHA256.hash(data: pixels)).base64EncodedString() }
    public init(id: String, generation: Int, pixels: Data) {
        self.id = id
        self.generation = generation
        self.pixels = pixels
    }
}

extension Coordinator {
    public func artwork(_ id: String) throws -> ArtworkRecord? {
        guard let row = try db.run("SELECT generation,pixels,digest FROM branding WHERE project=?", [id]).first
        else { return nil }
        guard let generation = Int(row[0]), let data = Data(base64Encoded: row[1]) else {
            throw StoreError.schema
        }
        let record = ArtworkRecord(id: id, generation: generation, pixels: data)
        guard record.digest == row[2] else { throw StoreError.schema }
        return record
    }

    public func revisions(_ id: String) throws -> [DefinitionRecord] {
        try db.run(
            """
            SELECT d.revision,d.body,d.digest,a.generation,a.label,p.enabled FROM definitions d
            JOIN active_definitions a ON d.project=a.project JOIN projects p ON p.id=d.project
            WHERE d.project=? ORDER BY d.revision DESC
            """, [id]
        ).map { row in
            guard let revision = Int(row[0]), let generation = Int(row[3]) else { throw StoreError.schema }
            let record = DefinitionRecord(
                id: id, revision: revision, label: row[4], bytes: Data(row[1].utf8),
                generation: generation, enabled: row[5] == "1")
            guard record.digest == row[2] else { throw StoreError.schema }
            return record
        }
    }

    public func setStandardEnabled(_ record: DefinitionRecord, enabled: Bool) throws {
        try db.transaction {
            guard
                try db.scalar("SELECT generation FROM active_definitions WHERE project=?", [record.id])
                    == String(record.generation)
            else { throw StoreError.conflict }
            try db.run("UPDATE projects SET enabled=? WHERE id=?", [enabled ? "1" : "0", record.id])
            try db.run("UPDATE active_definitions SET generation=generation+1 WHERE project=?", [record.id])
        }
    }
}

extension Coordinator {
    public func projectsSeeded() throws -> Bool {
        try db.scalar("SELECT count(*) FROM project_setup") == "1"
    }
    public func finishProjectSetup() throws {
        try db.run("INSERT OR IGNORE INTO project_setup VALUES (1)")
    }
}

extension Coordinator {
    public func installationID() throws -> String {
        try db.scalar("SELECT token FROM installation")
    }
}

extension Coordinator {
    public func conflicts(_ id: String) throws -> [String] {
        try db.run("SELECT uuid,receipt,ciphertext FROM pair_conflicts WHERE project=? ORDER BY uuid", [id])
            .map { $0[0] + " · " + $0[1] + " · " + $0[2] }
    }
}

extension Coordinator {
    public func prepareKey(_ id: String, reference: UUID) throws {
        try db.transaction {
            guard
                try db.scalar(
                    "SELECT count(*) FROM active_definitions JOIN projects ON id=project WHERE project=? AND enabled=1",
                    [id]) == "1"
            else { throw StoreError.invalidTransition }
            try db.run("INSERT INTO pending_keys VALUES (?,?)", [id, reference.uuidString])
        }
    }

    public func finishKey(_ id: String, reference: UUID) throws {
        try db.run("DELETE FROM pending_keys WHERE project=? AND token=?", [id, reference.uuidString])
    }
}

public struct LegacyCase: Identifiable, Sendable {
    public let id: Int64
    public let project: Project
    public let disposition: String
}

extension Coordinator {
    public func legacyHistory() throws -> [LegacyCase] {
        try db.run("""
            SELECT id,project,disposition FROM submissions
            WHERE project IN ('wsprrypi','qrssmac') ORDER BY id DESC LIMIT 500
            """).map { row in
                guard let id = Int64(row[0]), let project = Project(rawValue:row[1]) else { throw StoreError.schema }
                return LegacyCase(id:id,project:project,disposition:row[2])
            }
    }

    /// Only the dedicated manual ledger may use this path. Pre-v4 digests attest to
    /// the bytes at backup time, never to the sender or a previous inspection.
    public func backupManualStore(to destination: URL) throws {
        guard try db.scalar("SELECT count(*) FROM dropbox_pages") == "0",
              try db.scalar("SELECT count(*) FROM provider_cursors") == "0" else { throw StoreError.conflict }
        try db.transaction {
            for row in try db.run("""
                SELECT s.id,s.project,s.bytes,a.name FROM submissions s JOIN artifacts a ON a.submission=s.id
                WHERE s.transport='downloaded' AND s.project IN ('wsprrypi','qrssmac')
                  AND s.id NOT IN (SELECT submission FROM manual_originals)
                """) {
                guard let project = Project(rawValue:row[1]), let size = Int64(row[2]), (1...project.manualLimit).contains(size)
                else { throw StoreError.limit }
                let data = try retainedBytes(vault.openIncoming(row[3],size:size),size:size)
                try db.run("INSERT INTO manual_originals VALUES (?,?)",[row[0],Data(SHA256.hash(data:data)).base64EncodedString()])
            }
        }
        try backup(to:destination)
    }
}

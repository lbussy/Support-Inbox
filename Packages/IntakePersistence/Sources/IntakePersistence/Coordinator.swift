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
    public func admitManual(_ item: Declaration) throws -> Int64 {
        try db.transaction { try insert(item, manual: true) }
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
        for row in try db.run("SELECT name,bytes,digest FROM retained JOIN artifacts USING(submission) JOIN submissions ON id=submission") {
            guard let size = Int64(row[1]), size > 0, size <= Project.wsprrypi.encryptedLimit,
                  try target.space() >= limits.reserve, try target.space() - limits.reserve >= size else { throw StoreError.limit }
            let bytes = try retainedBytes(vault.openIncoming(row[0], size: size), size: size)
            guard Data(SHA256.hash(data: bytes)).base64EncodedString() == row[2] else { throw StoreError.conflict }
            try target.write(bytes, name: row[0], interrupt: interrupt)
        }
        try db.copy(to: output)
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

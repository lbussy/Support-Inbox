import Foundation
import SQLite3

public enum StoreError: Error, Equatable {
    case database, schema, unsafePath, locked, limit, conflict, invalidTransition, unavailable
}

/// Only the coordinator owns this connection. Every statement finishes before an actor suspension.
final class Database {
    private let handle: OpaquePointer
    typealias Row = [String]

    init(_ file: URL) throws {
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOFOLLOW | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(file.path, &db, flags, nil) == SQLITE_OK, let db else {
            sqlite3_close_v2(db)
            throw StoreError.database
        }
        handle = db
        try run("PRAGMA trusted_schema=OFF")
        // Keep the metadata database within 32 MiB regardless of SQLite page size.
        guard let pageSize = try Int(scalar("PRAGMA page_size")), pageSize > 0 else {
            throw StoreError.schema
        }
        let pages = 32 * 1024 * 1024 / pageSize
        guard try scalar("PRAGMA max_page_count=\(pages)") == String(pages) else { throw StoreError.limit }
        try run("PRAGMA foreign_keys=ON")
        try run("PRAGMA synchronous=FULL")
        try run("PRAGMA temp_store=MEMORY")
        guard try scalar("PRAGMA foreign_keys") == "1",
              try scalar("PRAGMA journal_mode=DELETE") == "delete" else { throw StoreError.database }
    }

    deinit { sqlite3_close_v2(handle) }

    @discardableResult
    func run(_ sql: String, _ values: [String] = []) throws -> [Row] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw StoreError.database
        }
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_bind_parameter_count(stmt) == values.count else { throw StoreError.database }
        for (index, value) in values.enumerated() {
            guard !value.utf8.contains(0),
                  sqlite3_bind_text(stmt, Int32(index + 1), value, -1,
                                    unsafeBitCast(-1, to: sqlite3_destructor_type.self)) == SQLITE_OK
            else { throw StoreError.database }
        }
        var rows: [Row] = []
        while true {
            switch sqlite3_step(stmt) {
            case SQLITE_DONE: return rows
            case SQLITE_ROW:
                var row: Row = []
                for column in 0..<sqlite3_column_count(stmt) {
                    guard let value = sqlite3_column_text(stmt, column) else { throw StoreError.database }
                    row.append(String(cString: value))
                }
                rows.append(row)
            case SQLITE_FULL: throw StoreError.limit
            default: throw StoreError.database
            }
        }
    }

    func scalar(_ sql: String, _ values: [String] = []) throws -> String {
        guard let value = try run(sql, values).first?.first else { throw StoreError.database }
        return value
    }

    func transaction<T>(_ work: () throws -> T) throws -> T {
        try run("BEGIN IMMEDIATE")
        do {
            let result = try work()
            try run("COMMIT")
            return result
        } catch {
            try? runRollback()
            throw error
        }
    }

    private func runRollback() throws { try run("ROLLBACK") }

    func copy(to target: Database) throws {
        guard let job = sqlite3_backup_init(target.handle, "main", handle, "main") else {
            throw StoreError.database
        }
        let result = sqlite3_backup_step(job, -1)
        let finish = sqlite3_backup_finish(job)
        guard result == SQLITE_DONE, finish == SQLITE_OK else { throw StoreError.database }
        try target.validate()
    }

    func validate() throws {
        guard try scalar("PRAGMA quick_check(1)") == "ok",
              try run("PRAGMA foreign_key_check").isEmpty else { throw StoreError.database }
    }

    func migrate(_ steps: [[String]] = Database.steps) throws {
        let target = steps.count
        try transaction {
            guard let version = try Int(scalar("PRAGMA user_version")),
                  (0...target).contains(version) else { throw StoreError.schema }
            if version == 0 {
                guard try scalar("SELECT count(*) FROM sqlite_schema") == "0" else { throw StoreError.schema }
            } else {
                guard try run("SELECT version FROM schema_migrations ORDER BY version") ==
                        (1...version).map({ [String($0)] }) else { throw StoreError.schema }
            }
            for index in version..<target {
                for sql in steps[index] { try run(sql) }
                try run("INSERT INTO schema_migrations VALUES (?,unixepoch())", [String(index + 1)])
                try run("PRAGMA user_version=\(index + 1)")
            }
            try validate()
        }
    }

    static let steps: [[String]] = [
        [
            "CREATE TABLE schema_migrations(version INTEGER PRIMARY KEY, applied INTEGER NOT NULL) STRICT",
            "CREATE TABLE projects(id TEXT PRIMARY KEY, enabled INTEGER NOT NULL CHECK(enabled IN (0,1))) STRICT",
            "INSERT INTO projects VALUES ('wsprrypi',1), ('qrssmac',1)",
            """
            CREATE TABLE submissions(
                id INTEGER PRIMARY KEY, project TEXT NOT NULL REFERENCES projects(id),
                identity TEXT NOT NULL, revision INTEGER NOT NULL CHECK(revision>0),
                artifact TEXT NOT NULL, bytes INTEGER NOT NULL CHECK(bytes>0),
                transport TEXT NOT NULL DEFAULT 'ready' CHECK(transport IN ('ready','downloading','downloaded')),
                verification TEXT NOT NULL DEFAULT 'unchecked' CHECK(verification='unchecked'),
                disposition TEXT NOT NULL DEFAULT 'open' CHECK(disposition IN ('open','review','quarantine','stale')),
                UNIQUE(project,identity,revision)
            ) STRICT
            """,
            """
            CREATE TABLE processing_jobs(
                submission INTEGER PRIMARY KEY REFERENCES submissions(id),
                state TEXT NOT NULL CHECK(state IN ('queued','running','retry','blocked','done')),
                owner TEXT UNIQUE, failures INTEGER NOT NULL DEFAULT 0 CHECK(failures BETWEEN 0 AND 4),
                due INTEGER NOT NULL DEFAULT 0,
                CHECK((state='running')=(owner IS NOT NULL))
            ) STRICT
            """,
            """
            CREATE TABLE artifacts(
                submission INTEGER PRIMARY KEY REFERENCES submissions(id),
                name TEXT UNIQUE NOT NULL, phase TEXT NOT NULL CHECK(phase IN ('writing','present','uncertain'))
            ) STRICT
            """,
            """
            CREATE TABLE processing_events(
                id INTEGER PRIMARY KEY, submission INTEGER NOT NULL REFERENCES submissions(id),
                kind TEXT NOT NULL CHECK(kind IN ('queued','claimed','retry','downloaded','stale','review','quarantine')),
                created INTEGER NOT NULL DEFAULT (unixepoch())
            ) STRICT
            """,
            "CREATE INDEX due_jobs ON processing_jobs(state,due)",
            "CREATE TABLE provider_cursors(project TEXT PRIMARY KEY REFERENCES projects(id), sequence INTEGER NOT NULL CHECK(sequence>=0)) STRICT",
            "CREATE INDEX event_subject ON processing_events(submission,id)",
            """
            CREATE TRIGGER cap_events AFTER INSERT ON processing_events BEGIN
                DELETE FROM processing_events WHERE id <= NEW.id - 500;
            END
            """
        ],
        [
            """
            CREATE TABLE dropbox_pages(
                project TEXT PRIMARY KEY REFERENCES projects(id),
                generation INTEGER NOT NULL CHECK(generation>0),
                rebuilding INTEGER NOT NULL CHECK(rebuilding IN (0,1)),
                inventory TEXT NOT NULL
            ) STRICT
            """
        ],
        [
            "CREATE TABLE maintenance(project TEXT PRIMARY KEY REFERENCES projects(id), body TEXT NOT NULL) STRICT",
            "CREATE TABLE retained(submission INTEGER PRIMARY KEY REFERENCES submissions(id), digest TEXT NOT NULL) STRICT",
            "CREATE TABLE maintenance_operations(token TEXT PRIMARY KEY, body TEXT NOT NULL) STRICT"
        ],
        [
            "CREATE TABLE pending_keys(project TEXT PRIMARY KEY REFERENCES projects(id), token TEXT NOT NULL UNIQUE) STRICT",
            "CREATE TABLE installation(token TEXT PRIMARY KEY) STRICT",
            "INSERT INTO installation VALUES (hex(randomblob(16)))",
            "CREATE TABLE project_setup(seeded INTEGER PRIMARY KEY CHECK(seeded=1)) STRICT",
            """
            CREATE TABLE definitions(
                project TEXT NOT NULL REFERENCES projects(id) CHECK(project NOT IN ('wsprrypi','qrssmac')),
                revision INTEGER NOT NULL CHECK(revision BETWEEN 1 AND 2147483647),
                body TEXT NOT NULL CHECK(length(body) BETWEEN 1 AND 262144),
                digest TEXT NOT NULL CHECK(length(digest)=64),
                PRIMARY KEY(project,revision)
            ) STRICT
            """,
            """
            CREATE TABLE active_definitions(
                project TEXT PRIMARY KEY, revision INTEGER NOT NULL,
                label TEXT NOT NULL COLLATE NOCASE UNIQUE,
                generation INTEGER NOT NULL CHECK(generation>0),
                FOREIGN KEY(project,revision) REFERENCES definitions(project,revision)
            ) STRICT
            """,
            """
            CREATE TABLE manual_originals(
                submission INTEGER PRIMARY KEY REFERENCES submissions(id),
                digest TEXT NOT NULL CHECK(length(digest)=44)
            ) STRICT
            """,
            """
            CREATE TABLE standard_cases(
                submission INTEGER PRIMARY KEY REFERENCES manual_originals(submission),
                project TEXT NOT NULL, revision INTEGER NOT NULL, created INTEGER NOT NULL DEFAULT(unixepoch()),
                uuid TEXT, receipt TEXT, key_label TEXT, recipient TEXT,
                outcome TEXT NOT NULL DEFAULT 'pending' CHECK(outcome IN ('pending','inspected','blocked')),
                UNIQUE(project,uuid),
                FOREIGN KEY(project,revision) REFERENCES definitions(project,revision)
            ) STRICT
            """,
            """
            CREATE TABLE pair_conflicts(
                project TEXT NOT NULL REFERENCES projects(id), uuid TEXT NOT NULL,
                receipt TEXT NOT NULL, ciphertext TEXT NOT NULL,
                PRIMARY KEY(project,uuid,receipt,ciphertext)
            ) STRICT
            """,
            """
            CREATE TABLE branding(
                project TEXT PRIMARY KEY REFERENCES active_definitions(project),
                generation INTEGER NOT NULL CHECK(generation>0),
                pixels TEXT NOT NULL, digest TEXT NOT NULL
            ) STRICT
            """
        ]
    ]
}

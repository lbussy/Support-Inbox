import Foundation
import Darwin

/// Compile with the persistence sources so the fault hooks stay internal to the module.
@main
struct Interrupt {
    static func main() async throws {
        let action = CommandLine.arguments[1]
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Store")
        let item = Declaration(project: .wsprrypi, identity: UUID(uuidString: "00000000-0000-4000-8000-000000000011")!,
                               revision: 1, artifact: UUID(uuidString: "00000000-0000-4000-8000-000000000012")!,
                               bytes: 90000)
        if action == "activation" {
            let vault = try Vault(root: root)
            let db = try vault.database()
            try db.migrate()
            try db.run("BEGIN IMMEDIATE")
            try db.run("INSERT INTO projects VALUES ('weather',1)")
            try db.run("INSERT INTO definitions VALUES ('weather',1,'{}',hex(randomblob(32)))")
            _exit(86)
        }
        if action == "transaction" {
            let vault = try Vault(root: root)
            let db = try vault.database()
            try db.migrate()
            try db.run("BEGIN IMMEDIATE")
            try db.run("UPDATE projects SET enabled=0")
            _exit(86)
        }
        let store = try Coordinator(root: root, now: { 100 }, interrupt: { step in
            if String(describing: step) == action { _exit(86) }
        })
        if action == "verify-activation" {
            let records = try await store.definitions()
            precondition(records.isEmpty)
            print(action, "passed")
            return
        }
        if ["standardStored","standardBlocked","pendingKey"].contains(action) {
            let record = DefinitionRecord(id:"weather",revision:1,label:"Weather",
                                          bytes:Data("snapshot".utf8),generation:0,enabled:true)
            try await store.applyDefinitions([record])
            if action == "pendingKey" {
                try await store.prepareKey("weather",reference:item.identity)
                _exit(86)
            }
            let id = try await store.saveStandardZIP(Data("synthetic".utf8),project:"weather",generation:1)
            if action == "standardBlocked" {
                let generation = try await store.standardOriginal(id,project:"weather").2
                try await store.recordStandardInspection(id,project:"weather",valid:false,generation:generation)
            }
            _exit(86)
        }
        if action == "verify-pendingKey" {
            do {
                try await store.prepareKey("weather",reference:UUID())
                fatalError("Pending enrollment replaced")
            } catch StoreError.database {}
            print(action, "passed")
            return
        }
        if action == "verify-standardStored" || action == "verify-standardBlocked" {
            let cases = try await store.standardCases(project:"weather")
            let blocked = action == "verify-standardBlocked"
            precondition(cases.count == 1 && cases[0].outcome == (blocked ? "blocked":"pending"))
            do {
                let (bytes,_,_) = try await store.standardOriginal(cases[0].id,project:"weather")
                precondition(!blocked && bytes == Data("synthetic".utf8))
            } catch StoreError.invalidTransition { precondition(blocked) }
            print(action, "passed")
            return
        }
        if action == "cursor" || action == "cursorCommitted" {
            try await store.recordDropboxPage(.wsprrypi, after: 0, inventory: Data("checkpoint".utf8),
                                              rebuilding: true, stale: [])
            if action == "cursorCommitted" { _exit(86) }
            fatalError("Page fault not injected")
        }
        if action == "verify-cursor" || action == "verify-cursorCommitted" {
            let page = try await store.dropboxPage(.wsprrypi)
            let committed = action == "verify-cursorCommitted"
            precondition(page.generation == (committed ? 1 : 0))
            precondition(page.inventory == (committed ? Data("checkpoint".utf8) : Data()))
            print(action, "passed")
            return
        }
        let id = try await store.admit(item)
        if action.hasPrefix("verify-") {
            let state = try await store.snapshot(id)
            let usage = try await store.usage()
            precondition(state.verification == "unchecked")
            switch action {
            case "verify-transaction":
                precondition(state.job == "queued" && usage.reserved == 90000)
            case "verify-claimed":
                precondition(state.job == "retry" && state.failures == 1 && state.due == 115)
            case "verify-writing", "verify-written", "verify-moved":
                precondition(state.disposition == "quarantine" && state.job == "blocked")
                precondition(usage.stored == (action == "verify-writing" ? 65536 : 90000))
            case "verify-committed":
                precondition(state.job == "done" && usage.stored == 90000 && usage.reserved == 0)
            default: fatalError("Unknown checkpoint")
            }
            print(action, "passed")
            return
        }
        let lease = try await store.claim(id)
        if action == "claimed" { _exit(86) }
        try await store.finish(lease, data: Data(count: 90000))
        if action == "committed" { _exit(86) }
        fatalError("Checkpoint never reached")
    }
}

import Foundation
import IntakeSecurity
import IntakePersistence

public struct Concern: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name = "", contact = "", notes = "", issue = ""
    public var callsign: String?
    public var email: String?
    public var inboxEmail: String {
        if let email, !email.isEmpty { return email }
        // Older records used a free-form contact field. Keep private prose out of the list.
        let parts = contact.split(separator: "@", omittingEmptySubsequences: false)
        return parts.count == 2 && parts.allSatisfy { !$0.isEmpty } &&
            !contact.contains(where: { $0.isWhitespace }) ? contact : ""
    }
    public var invitations = [UUID]()
    public init(id: UUID = UUID()) { self.id = id }
}

// Store separately from receipts and the sync database. The app's single
// instance lock plus revision comparison prevents stale settings writes.
public struct SupportBook: Codable, Equatable, Sendable {
    public var records = [Concern]()
    public init() {}

    func validate() throws {
        let ids = records.flatMap(\.invitations)
        guard records.count <= 4096, Set(records.map(\.id)).count == records.count,
              ids.count <= 8192, Set(ids).count == ids.count else { throw SyncError.invalid }
        for item in records {
            guard item.name.utf8.count <= 256, item.contact.utf8.count <= 512,
                  item.notes.utf8.count <= 4096,
                  (item.callsign?.utf8.count ?? 0) <= 256, (item.email?.utf8.count ?? 0) <= 512,
                  item.issue.isEmpty || (item.issue.utf8.count <= 10 && item.issue.first != "0" &&
                    item.issue.utf8.allSatisfy { (48...57).contains($0) })
            else { throw SyncError.invalid }
        }
    }

    public func match(issue: String?, invitation: UUID?) -> [Concern] {
        if let invitation { return records.filter { $0.invitations.contains(invitation) } }
        guard let issue, !issue.isEmpty else { return [] }
        return records.filter { $0.issue == issue }
    }
}

@MainActor public struct BookStore {
    private struct Stored: Codable {
        let namespace: String
        let book: SupportBook
    }
    private let namespace: String
    private let file: URL
    public init(root: URL, namespace: String) throws {
        guard namespace.utf8.count == 64, namespace.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
        else { throw SyncError.invalid }
        self.namespace = namespace
        let dir = root.appendingPathComponent("Support Inbox Contacts " + namespace)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let attrs = try FileManager.default.attributesOfItem(atPath: dir.path)
        guard attrs[.type] as? FileAttributeType == .typeDirectory,
              attrs[.ownerAccountID] as? UInt32 == getuid(),
              attrs[.posixPermissions] as? Int == 0o700 else { throw SyncError.storage }
        file = dir.appendingPathComponent("local.json")
    }

    public func load() throws -> SupportBook {
        let attrs: [FileAttributeKey: Any]
        do { attrs = try FileManager.default.attributesOfItem(atPath: file.path) }
        catch CocoaError.fileReadNoSuchFile { return SupportBook() }
        guard attrs[.type] as? FileAttributeType == .typeRegular,
              let size = attrs[.size] as? Int, size <= 8_388_608 else { throw SyncError.storage }
        let stored = try JSONDecoder().decode(Stored.self, from: Data(contentsOf: file))
        guard stored.namespace == namespace else { throw SyncError.invalid }
        let book = stored.book
        try book.validate()
        return book
    }

    public func save(_ book: SupportBook, replacing previous: SupportBook) throws {
        try book.validate()
        guard try load() == previous else { throw SyncError.changed }
        let bytes = try JSONEncoder().encode(Stored(namespace: namespace, book: book))
        guard bytes.count <= 8_388_608 else { throw SyncError.limit }
        try bytes.write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        guard try load() == book else { throw SyncError.storage }
    }
}

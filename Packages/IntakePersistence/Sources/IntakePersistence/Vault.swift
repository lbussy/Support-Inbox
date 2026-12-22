import Darwin
import Foundation

public struct Limits: Sendable {
    public let bytes: Int64
    public let reserve: Int64
    public let outstanding: Int
    public init(bytes: Int64 = 512 * 1024 * 1024, reserve: Int64 = 1024 * 1024 * 1024,
                outstanding: Int = 128) {
        self.bytes = bytes
        self.reserve = reserve
        self.outstanding = outstanding
    }
}

/// Root is a dedicated child of a trusted, existing user directory. Never use a reporter path.
final class Vault {
    let root: URL
    private let owner: Int32
    private let staging: Int32
    private let incoming: Int32
    private static let folders = ["Database", "Incoming", "Staging", "Quarantine", "Resolved", "Diagnostics",
                                  "Retained", "Retained/WsprryPi", "Retained/QRSSMac"]

    init(root: URL, backupOf source: URL? = nil) throws {
        guard root.isFileURL, !root.path.utf8.contains(0) else { throw StoreError.unsafePath }
        guard let parent = realpath(root.deletingLastPathComponent().path, nil) else {
            throw StoreError.unsafePath
        }
        defer { free(parent) }
        let directory = URL(fileURLWithPath: String(cString: parent), isDirectory: true)
        if let source {
            var relationship = FileManager.URLRelationship.other
            try FileManager.default.getRelationship(&relationship, ofDirectoryAt: source, toItemAt: directory)
            guard relationship == .other else { throw StoreError.conflict }
        }
        // Never put working files beside an import or in a redirected sync folder.
        let requested = root.deletingLastPathComponent().path
        let local = requested.hasPrefix("/var/") || requested == "/tmp" || requested.hasPrefix("/tmp/")
            ? "/private" + requested : requested
        let path = directory.path
        let support = URL.applicationSupportDirectory.path
        let components = directory.pathComponents + [root.lastPathComponent]
        let cloud = components.contains { part in
            let name = part.lowercased()
            return name.hasPrefix("dropbox") || name.hasPrefix("onedrive") || name == "cloudstorage" ||
                name == "mobile documents" || name.hasPrefix("icloud drive")
        }
        var volume = statfs()
        guard path.utf8.elementsEqual(local.utf8), !cloud,
              path == support || path == "/private/tmp" || path.hasPrefix("/private/tmp/") ||
              path.hasPrefix("/private/var/folders/"),
              statfs(path, &volume) == 0, volume.f_flags & UInt32(MNT_LOCAL) != 0,
              !["", ".", "..", "/"].contains(root.lastPathComponent)
        else { throw StoreError.unsafePath }
        let root = directory.appendingPathComponent(root.lastPathComponent, isDirectory: true)
        if source != nil {
            // Reserve a fresh backup root before creating any of its children.
            guard mkdir(root.path, 0o700) == 0 else {
                throw errno == EEXIST ? StoreError.conflict : StoreError.unsafePath
            }
        }
        self.root = root
        try Self.directory(root)
        let fd = open(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw StoreError.unsafePath }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            throw StoreError.locked
        }
        owner = fd
        do {
            for folder in Self.folders { try Self.directory(root.appendingPathComponent(folder)) }
            let s = openat(fd, "Staging", O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            let i = openat(fd, "Incoming", O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard s >= 0, i >= 0 else {
                if s >= 0 { close(s) }
                if i >= 0 { close(i) }
                throw StoreError.unsafePath
            }
            staging = s
            incoming = i
        } catch {
            close(fd)
            throw error
        }
    }

    deinit {
        close(staging)
        close(incoming)
        // A concurrent spawn can briefly hold a duplicate until exec closes it.
        // Explicitly release our advisory lock before the next coordinator opens.
        _ = flock(owner, LOCK_UN)
        close(owner)
    }

    private static func directory(_ url: URL) throws {
        guard mkdir(url.path, 0o700) == 0 || errno == EEXIST else { throw StoreError.unsafePath }
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_uid == geteuid(),
              info.st_mode & S_IFMT == S_IFDIR, info.st_mode & 0o777 == 0o700
        else { throw StoreError.unsafePath }
    }

    private static func validate(_ descriptor: Int32, at path: URL) throws {
        var opened = stat()
        var current = stat()
        guard fstat(descriptor, &opened) == 0, lstat(path.path, &current) == 0,
              current.st_dev == opened.st_dev, current.st_ino == opened.st_ino,
              current.st_mode & S_IFMT == S_IFDIR, current.st_mode & 0o777 == 0o700
        else { throw StoreError.unsafePath }
    }

    private func validateHandles() throws {
        try Self.validate(owner, at: root)
        try Self.validate(staging, at: root.appendingPathComponent("Staging"))
        try Self.validate(incoming, at: root.appendingPathComponent("Incoming"))
    }

    private static func size(_ url: URL) throws -> Int64? {
        var info = stat()
        if lstat(url.path, &info) != 0 {
            guard errno == ENOENT else { throw StoreError.unsafePath }
            return nil
        }
        guard info.st_uid == geteuid(), info.st_nlink == 1, info.st_mode & S_IFMT == S_IFREG,
              info.st_mode & 0o077 == 0 else { throw StoreError.unsafePath }
        return info.st_size
    }

    func database(fresh: Bool = false) throws -> Database {
        let file = root.appendingPathComponent("Database/support-inbox.sqlite")
        let existing = try Self.size(file)
        for suffix in ["-journal", "-wal", "-shm"] {
            if try Self.size(URL(fileURLWithPath: file.path + suffix)) != nil && existing == nil {
                throw StoreError.unsafePath
            }
        }
        if existing == nil {
            let fd = open(file.path, O_CREAT | O_EXCL | O_NOFOLLOW | O_RDWR | O_CLOEXEC, 0o600)
            guard fd >= 0 else { throw StoreError.unsafePath }
            close(fd)
        } else if fresh {
            throw StoreError.conflict
        }
        return try Database(file)
    }

    func space() throws -> Int64 {
        var info = statfs()
        guard fstatfs(owner, &info) == 0 else { throw StoreError.unavailable }
        let value = UInt64(info.f_bavail).multipliedReportingOverflow(by: UInt64(info.f_bsize))
        guard !value.overflow, let result = Int64(exactly: value.partialValue) else { throw StoreError.limit }
        return result
    }

    func scratch() throws -> FileHandle {
        try validateHandles()
        let name = UUID().uuidString
        let fd = openat(staging, name, O_CREAT | O_RDWR | O_EXCL | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw StoreError.unavailable }
        guard unlinkat(staging, name, 0) == 0 else {
            close(fd)
            throw StoreError.unavailable
        }
        return FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    }

    func checkedIncomingURL(_ name: String, matching file: FileHandle) throws -> URL {
        try validateHandles()
        let url = root.appendingPathComponent("Incoming").appendingPathComponent(name)
        var opened = stat()
        var current = stat()
        guard UUID(uuidString: name)?.uuidString == name,
              fstat(file.fileDescriptor, &opened) == 0, lstat(url.path, &current) == 0,
              current.st_dev == opened.st_dev, current.st_ino == opened.st_ino, current.st_nlink == 1
        else { throw StoreError.unsafePath }
        return url
    }

    func openIncoming(_ name: String, size: Int64) throws -> FileHandle {
        try validateHandles()
        guard UUID(uuidString: name)?.uuidString == name else { throw StoreError.unsafePath }
        let fd = openat(incoming, name, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw StoreError.unavailable }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_uid == geteuid(), info.st_nlink == 1,
              info.st_mode & S_IFMT == S_IFREG, info.st_mode & 0o077 == 0, info.st_size == size else {
            close(fd)
            throw StoreError.unsafePath
        }
        return FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    }

    func inventory() throws -> [String: Int64] {
        try validateHandles()
        var files: [String: Int64] = [:]
        // Old vaults reserved this empty tree. Never create, move, or accept files in it.
        let legacy = ["Verified", "Verified/WsprryPi", "Verified/QRSSMac"]
        let folders = Self.folders + legacy
        for folder in folders where folder != "Database" {
            let path = root.appendingPathComponent(folder)
            if legacy.contains(folder) {
                var info = stat()
                if lstat(path.path, &info) != 0 {
                    guard errno == ENOENT else { throw StoreError.unsafePath }
                    continue
                }
                guard info.st_uid == geteuid(), info.st_mode & S_IFMT == S_IFDIR,
                      info.st_mode & 0o777 == 0o700 else { throw StoreError.unsafePath }
            } else {
                try Self.directory(path)
            }
            for name in try FileManager.default.contentsOfDirectory(atPath: path.path) {
                let relative = folder + "/" + name
                if folders.contains(relative) { continue }
                guard !legacy.contains(folder), !folder.hasPrefix("Retained"),
                      let length = try Self.size(path.appendingPathComponent(name))
                else { throw StoreError.unsafePath }
                files[relative] = length
            }
        }
        return files
    }

    /// The file name comes only from the opaque job owner. A collision never replaces evidence.
    func write(_ data: Data, name: String, interrupt: (Checkpoint) throws -> Void) throws {
        guard UUID(uuidString: name)?.uuidString == name else { throw StoreError.unsafePath }
        let fd = openat(staging, name, O_CREAT | O_WRONLY | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw StoreError.unsafePath }
        defer { close(fd) }
        try data.withUnsafeBytes { buffer in
            var offset = 0
            while offset < buffer.count {
                try Task.checkCancellation()
                let count = Darwin.write(fd, buffer.baseAddress!.advanced(by: offset),
                                         min(65536, buffer.count - offset))
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else { throw StoreError.unavailable }
                offset += count
                try interrupt(.writing)
            }
        }
        guard fsync(fd) == 0 else { throw StoreError.unavailable }
        try interrupt(.written)
        try validateHandles()
        guard renameatx_np(staging, name, incoming, name, UInt32(RENAME_EXCL)) == 0 else {
            throw StoreError.unsafePath
        }
        try interrupt(.moved)
        try validateHandles()
    }
}

extension Vault {
    /// Preserve the exact metadata before migrating. Vault originals stay in place.
    /// A previous attempt's copy is evidence and must never be overwritten.
    func preserveBeforeMigration(_ db: Database, reserve: Int64) throws {
        guard let version = try Int(db.scalar("PRAGMA user_version")) else { throw StoreError.schema }
        guard (1...3).contains(version) else { return }
        try validateHandles()
        try db.validate()
        guard let pages = try Int64(db.scalar("PRAGMA page_count")),
              let size = try Int64(db.scalar("PRAGMA page_size")), size > 0,
              let available = try? space(), available >= reserve, pages <= (available - reserve) / size
        else { throw StoreError.limit }
        let directory = root.appendingPathComponent("Database")
        let marker = directory.appendingPathComponent("before-v4-v\(version).sqlite")
        if try Self.size(marker) != nil {
            let prior = try Database(marker)
            try prior.validate()
            guard try prior.scalar("PRAGMA user_version") == String(version) else { throw StoreError.schema }
            return
        }
        let temporary = directory.appendingPathComponent(UUID().uuidString + ".sqlite")
        let fd = open(temporary.path,O_CREAT | O_EXCL | O_RDWR | O_NOFOLLOW_ANY | O_CLOEXEC,0o600)
        guard fd >= 0 else { throw StoreError.unsafePath }
        defer { close(fd) }
        do {
            let copy = try Database(temporary)
            try db.copy(to:copy)
            guard try copy.scalar("PRAGMA user_version") == String(version), fsync(fd) == 0 else { throw StoreError.schema }
        }
        guard renamex_np(temporary.path,marker.path,UInt32(RENAME_EXCL)) == 0 else { throw StoreError.conflict }
    }
}

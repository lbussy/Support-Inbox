import Darwin
import Foundation
import IntakePersistence
import IntakeSecurity

// A full, local view. No cursors, callbacks, or transport credentials are needed.
actor LocalIncoming: Provider {
    nonisolated let binding: ReaderBinding
    private var selected: SyncFolder?
    private var cache = [String: (FileIdentity, Entry)]()
    private(set) var skipped = 0

    init(binding: ReaderBinding) { self.binding = binding }

    func page(root: String, cursor: String?) throws -> Page { throw SyncError.invalid }

    func inventory(_ folder: SyncFolder, previous: [String: Entry]) throws -> Page {
        guard folder.namespace == binding.namespace else { throw SyncError.folderIdentity }
        try folder.check()
        let before = try SyncFolder.directory(folder.path)
        guard before.device == folder.identity.device, before.inode == folder.identity.inode else { throw SyncError.folderIdentity }
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        let root = URL(fileURLWithPath: folder.path, isDirectory: true)
        guard names.count <= 16384 else { throw SyncError.limit }
        let counts = Dictionary(grouping: names, by: { $0.lowercased() })
        var next = [String: (FileIdentity, Entry)]()
        var ignored = 0
        for name in names.sorted() {
            try Task.checkCancellation()
            let path = "/Incoming/" + name
            guard directStem(path, root: "/Incoming", project: .wsprrypi) != nil else { continue }
            let url = root.appendingPathComponent(name)
            guard counts[name.lowercased()]?.count == 1, let identity = try? FinderSelection.identity(url)
            else { ignored += 1; continue }
            guard next.count < 1024 else { throw SyncError.limit }
            if selected == folder, let saved = cache[path], saved.0 == identity {
                next[path] = saved
                continue
            }
            let data: Data
            do { data = try Self.read(url, identity: identity) }
            catch SyncError.changed { throw SyncError.changed }
            catch { ignored += 1; continue }
            let hash = Fingerprint.calculate(data).dropbox
            // Keep links, PIN proofs and review decisions across the switch from the API.
            if let old = previous[path.lowercased()], old.path == path, old.size == data.count, old.hash == hash {
                next[path] = (identity, old)
            } else {
                next[path] = (identity, Entry(tag: "file", path: path, id: "id:" + UUID().uuidString,
                    revision: hash, hash: hash, size: data.count))
            }
        }
        guard try SyncFolder.directory(folder.path) == before else { throw SyncError.changed }
        for (path, value) in next {
            let url = root.appendingPathComponent(String(path.dropFirst("/Incoming/".count)))
            guard (try? FinderSelection.identity(url)) == value.0 else { throw SyncError.changed }
        }
        selected = folder
        cache = next
        skipped = ignored
        return Page(entries: next.values.map { $0.1 }, cursor: "local", has_more: false)
    }

    private static func read(_ url: URL, identity: FileIdentity) throws -> Data {
        let fd = open(url.path, O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOFOLLOW_ANY)
        guard fd >= 0 else { throw SyncError.localInventory }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, FileIdentity(info) == identity else { throw SyncError.changed }
        let maximum: Int64 = url.path.hasSuffix(".receipt.json") ? 16384 : Project.wsprrypi.encryptedLimit
        guard info.st_size > 0, info.st_size <= maximum else { throw SyncError.limit }
        guard let data = try handle.read(upToCount: Int(info.st_size) + 1), data.count == info.st_size,
              try FinderSelection.identity(url) == identity else { throw SyncError.changed }
        return data
    }

    func download(_ object: ProviderObject) throws -> Data {
        guard let folder = selected, binding.accepts(object), let saved = cache[object.path],
              saved.1.id == object.id, saved.1.revision == object.revision else { throw SyncError.changed }
        try folder.check()
        let url = URL(fileURLWithPath: folder.path, isDirectory: true)
            .appendingPathComponent(String(object.path.dropFirst("/Incoming/".count)))
        let data = try Self.read(url, identity: saved.0)
        try folder.check()
        guard Fingerprint.calculate(data).dropbox == object.contentHash else { throw SyncError.changed }
        return data
    }
}

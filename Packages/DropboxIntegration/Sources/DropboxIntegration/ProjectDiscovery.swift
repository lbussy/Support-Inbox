import Darwin
import Foundation

extension SyncFolder {
    public func overlaps(_ other: URL) -> Bool {
        let a = location.standardizedFileURL.pathComponents.map { $0.lowercased() }
        let b = other.standardizedFileURL.pathComponents.map { $0.lowercased() }
        return a.starts(with: b) || b.starts(with: a)
    }

    /// Only directory entries are read. No child configuration, assets, or submissions.
    public func projectFolders(privateRoot: URL, legacy: URL?) throws -> [SyncFolder] {
        try check()
        let leaf = location.lastPathComponent.lowercased()
        guard !overlaps(privateRoot), location.pathComponents.count >= 4,
            location.standardizedFileURL != FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL,
            !leaf.hasPrefix("dropbox"), leaf != "cloudstorage",
            legacy == nil || !overlaps(legacy!) || location.pathComponents.count < legacy!.pathComponents.count
        else { throw ActionBlock.localFiles }
        let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard fd >= 0 else { throw ActionBlock.localFiles }
        guard let stream = fdopendir(fd) else {
            close(fd)
            throw ActionBlock.localFiles
        }
        defer { closedir(stream) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_dev == identity.device, info.st_ino == identity.inode
        else { throw ActionBlock.localFiles }
        var children = [SyncFolder]()
        var seen = Set<String>()
        for _ in 0..<512 {
            errno = 0
            guard let entry = readdir(stream) else {
                guard errno == 0 else { throw ActionBlock.localFiles }
                try check()
                return children.sorted { $0.path < $1.path }
            }
            let raw = withUnsafeBytes(of: entry.pointee.d_name) { Array($0.prefix { $0 != 0 }) }
            guard let name = String(bytes: raw, encoding: .utf8), !name.hasPrefix("."), raw.count <= 128,
                !name.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
                fstatat(fd, name, &info, AT_SYMLINK_NOFOLLOW) == 0, info.st_mode & S_IFMT == S_IFDIR,
                info.st_flags & UInt32(SF_DATALESS) == 0, info.st_dev == identity.device
            else { continue }
            let child = try SyncFolder(
                location.appendingPathComponent(name, isDirectory: true), namespace: namespace)
            if let legacy, child.overlaps(legacy) { continue }
            guard child.identity.device == info.st_dev, child.identity.inode == info.st_ino,
                children.count < 64, seen.insert(name.lowercased()).inserted
            else { throw ActionBlock.localFiles }
            children.append(child)
        }
        throw ActionBlock.localFiles
    }
}

extension SyncFolder {
    public func standardReceipts() throws -> [URL] {
        try check()
        let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard fd >= 0 else { throw ActionBlock.localFiles }
        guard let stream = fdopendir(fd) else {
            close(fd)
            throw ActionBlock.localFiles
        }
        defer { closedir(stream) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_dev == identity.device, info.st_ino == identity.inode
        else { throw ActionBlock.localFiles }
        var result = [URL]()
        for _ in 0..<2048 {
            errno = 0
            guard let entry = readdir(stream) else {
                guard errno == 0 else { throw ActionBlock.localFiles }
                try check()
                return result.sorted { $0.path < $1.path }
            }
            let name = withUnsafeBytes(of: entry.pointee.d_name) {
                String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
            }
            guard name.hasSuffix(".receipt.json"), name.utf8.count == 49,
                UUID(uuidString: String(name.prefix(36)))?.uuidString.lowercased() == String(name.prefix(36))
            else { continue }
            result.append(location.appendingPathComponent(name))
        }
        throw ActionBlock.localFiles
    }
}

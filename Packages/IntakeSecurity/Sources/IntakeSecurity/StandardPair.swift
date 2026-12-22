import CryptoKit
import Darwin
import Foundation

struct StandardPair {
    let uuid: String
    let receiptDigest: String
    let zipSize: Int
    let zipDigest: String

    init(receipt: Data, ciphertext: Data, name: String, policy: StandardReport, key: String) throws {
        guard receipt.count <= 16384, ciphertext.count <= policy.maxArchiveBytes + 65536,
            String(data: receipt, encoding: .utf8) != nil
        else { throw VerificationError.limit }
        var parser = Document(bytes: Array(receipt)[...])
        let fields = try parser.parse().fields(
            "version projectID submissionID filename keyID ciphertextBytes ciphertextSHA256 zipBytes zipSHA256")
        guard !parser.take(0), parser.bytes.isEmpty, fields["version"]?.number == 1,
            fields["projectID"]?.text == policy.id,
            let uuid = fields["submissionID"]?.text, UUID(uuidString: uuid)?.uuidString.lowercased() == uuid,
            fields["filename"]?.text == uuid + ".zip.age", name == uuid + ".receipt.json",
            key.wholeMatch(of: /[a-z0-9][a-z0-9-]{0,63}/) != nil, fields["keyID"]?.text == key,
            fields["ciphertextBytes"]?.number == ciphertext.count,
            fields["ciphertextSHA256"]?.text == SHA256.hash(data: ciphertext).hex,
            let size = fields["zipBytes"]?.number, (1...policy.maxArchiveBytes).contains(size),
            ciphertext.count > size, ciphertext.count <= size + 65536,
            let digest = fields["zipSHA256"]?.text, digest.wholeMatch(of: /[0-9a-f]{64}/) != nil,
            let marker = ciphertext.prefix(8192).range(of: Data("\n--- ".utf8)),
            let header = String(data: ciphertext[..<marker.lowerBound], encoding: .ascii),
            header.hasPrefix("age-encryption.org/v1\n-> X25519 "),
            header.components(separatedBy: "\n-> ").count == 2
        else { throw VerificationError.binding }
        self.uuid = uuid
        receiptDigest = SHA256.hash(data: receipt).hex
        zipSize = size
        zipDigest = digest
    }
}

/// Keep the directory and file handles open through the snapshot. Refuse cloud placeholders.
struct StableInput {
    let directory: FileHandle
    let file: FileHandle
    let url: URL
    let info: stat

    init(_ url: URL, maximum: Int) throws {
        guard url.isFileURL, !url.path.utf8.contains(0), !url.pathComponents.contains("..") else {
            throw InspectionFailure.source
        }
        self.url = url
        let dir = open(
            url.deletingLastPathComponent().path, O_RDONLY | O_NOFOLLOW_ANY | O_DIRECTORY | O_CLOEXEC)
        guard dir >= 0 else { throw InspectionFailure.source }
        directory = FileHandle(fileDescriptor: dir, closeOnDealloc: true)
        var value = stat()
        guard fstatat(dir, url.lastPathComponent, &value, AT_SYMLINK_NOFOLLOW) == 0,
            value.st_flags & UInt32(SF_DATALESS) == 0, value.st_mode & S_IFMT == S_IFREG,
            value.st_nlink == 1, value.st_size > 0, value.st_size <= maximum
        else { throw InspectionFailure.source }
        info = value
        let fd = openat(dir, url.lastPathComponent, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw InspectionFailure.source }
        file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        try verify()
    }

    func verify() throws {
        var dir = stat()
        var path = stat()
        var current = stat()
        var entry = stat()
        let fd = directory.fileDescriptor
        guard fstat(fd, &dir) == 0, lstat(url.deletingLastPathComponent().path, &path) == 0,
            dir.st_dev == path.st_dev, dir.st_ino == path.st_ino,
            fstat(file.fileDescriptor, &current) == 0,
            fstatat(fd, url.lastPathComponent, &entry, AT_SYMLINK_NOFOLLOW) == 0,
            current.st_dev == info.st_dev, current.st_ino == info.st_ino, current.st_nlink == 1,
            entry.st_dev == info.st_dev, entry.st_ino == info.st_ino,
            current.st_size == info.st_size, current.st_ctimespec.tv_sec == info.st_ctimespec.tv_sec,
            current.st_ctimespec.tv_nsec == info.st_ctimespec.tv_nsec
        else { throw InspectionFailure.source }
    }

    func bytes() throws -> Data {
        guard let data = try file.read(upToCount: Int(info.st_size) + 1), data.count == info.st_size else {
            throw InspectionFailure.source
        }
        try verify()
        return data
    }
}

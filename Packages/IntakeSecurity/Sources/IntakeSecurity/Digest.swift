import CryptoKit
import Darwin
import Foundation

public enum VerificationError: Error, Equatable {
    case unavailable, limit, malformedReceipt, binding, stale, providerHash, receiptHash, ciphertextHash
    case unapprovedKey, missingIdentity, denied, executable, timeout, authentication, archiveMismatch
}

extension SHA256.Digest {
    var hex: String { map { String(format: "%02x", $0) }.joined() }
}

public struct Fingerprint: Sendable, Equatable {
    public let size: Int
    public let sha256: String
    public let dropbox: String

    public static func calculate(_ bytes: Data) -> Self {
        var stream = StreamHash()
        stream.update(bytes)
        return stream.finish()
    }

    // A short read does not necessarily end a provider block.
    static func read(_ handle: FileHandle, limit: Int, consume: (Data) throws -> Void = { _ in }) throws -> Self {
        var metadata = stat()
        guard fstat(handle.fileDescriptor, &metadata) == 0,
              metadata.st_mode & S_IFMT == S_IFREG else { throw VerificationError.unavailable }
        guard limit >= 0, metadata.st_size <= limit else { throw VerificationError.limit }
        var stream = StreamHash()
        while true {
            try Task.checkCancellation()
            let count = min(65536, limit - stream.size) + (stream.size == limit ? 1 : 0)
            guard let part = try? handle.read(upToCount: count) ?? Data() else {
                throw VerificationError.unavailable
            }
            if part.isEmpty { break }
            guard part.count <= limit - stream.size else { throw VerificationError.limit }
            stream.update(part)
            try consume(part)
        }
        guard stream.size == metadata.st_size else { throw VerificationError.stale }
        return stream.finish()
    }
}

struct StreamHash {
    private var ordinary = SHA256()
    private var block = SHA256()
    private var aggregate = SHA256()
    private var pending = 0
    private(set) var size = 0

    mutating func update(_ data: Data) {
        ordinary.update(data: data)
        size += data.count
        var rest = data[...]
        while !rest.isEmpty {
            let n = min(4 * 1024 * 1024 - pending, rest.count)
            block.update(data: rest.prefix(n))
            rest = rest.dropFirst(n)
            pending += n
            if pending == 4 * 1024 * 1024 {
                aggregate.update(data: Data(block.finalize()))
                block = SHA256()
                pending = 0
            }
        }
    }

    mutating func finish() -> Fingerprint {
        if pending > 0 { aggregate.update(data: Data(block.finalize())) }
        return Fingerprint(size: size, sha256: ordinary.finalize().hex, dropbox: aggregate.finalize().hex)
    }
}

import CryptoKit
import Foundation
import zlib

public enum InspectionFailure: String, Error, Sendable {
    case unsafe = "Unsafe or damaged archive"
    case limit = "Inspection limit exceeded"
    case manifest = "Invalid manifest or inventory"
    case correlation = "Receipt and manifest disagree"
    case unsupported = "Unsupported format or collection mode"
    case storage = "Private storage unavailable"
    case source = "Cannot read this submission"
}

struct Member {
    let size: Int
    let digest: String
    let preview: String?
}

struct ArchiveReader {
    static let mib = 1 << 20
    let deadline: ContinuousClock.Instant
    let manifestName: String
    var manifest: Data?
    var files = [String: Member]()
    private var spellings = [String: String]()
    private var seen = Set<String>()
    private var leaves = Set<String>()
    private var parents = Set<String>()
    private var metadata = Set<String>()
    private var root: String?
    private(set) var remaining = 256 * mib
    private var previewBudget = 2 * mib

    init(pi: Bool, deadline: ContinuousClock.Instant = .now + .seconds(30)) {
        self.deadline = deadline
        manifestName = pi ? "manifest.json" : "support-bundle-manifest.json"
    }

    func checkpoint() throws {
        try Task.checkCancellation()
        guard ContinuousClock.now < deadline else { throw InspectionFailure.limit }
    }

    static func parts(_ path: String) throws -> [String] {
        guard path.utf8.count <= 1024, !path.contains("\\"), !path.contains(":"),
              !path.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else { throw InspectionFailure.unsafe }
        let pieces = path.components(separatedBy: "/")
        guard pieces.count <= 16, pieces.allSatisfy({
            !$0.isEmpty && $0 != "." && $0 != ".." && $0.utf8.count <= 255
        }) else { throw InspectionFailure.unsafe }
        return pieces
    }

    mutating func add(_ path: String, directory: Bool, contents: Data, pi: Bool, opaque: Bool = false) throws {
        try checkpoint()
        guard seen.count < 4096, contents.count <= min(remaining, 64 * Self.mib) else {
            throw InspectionFailure.limit
        }
        remaining -= contents.count
        let name = directory && path.hasSuffix("/") ? String(path.dropLast()) : path
        let parts = try Self.parts(name)
        guard seen.insert(name).inserted, directory ? contents.isEmpty : parts.count >= 2,
              !pi || parts[0] == "bundle" else { throw InspectionFailure.unsafe }
        var prefix = ""
        for (i, part) in parts.enumerated() {
            prefix += (i == 0 ? "" : "/") + part
            let key = prefix.precomposedStringWithCanonicalMapping.folding(options: .caseInsensitive, locale: nil)
            if let previous = spellings[key], !previous.utf8.elementsEqual(prefix.utf8) {
                throw InspectionFailure.unsafe
            }
            spellings[key] = prefix
            if i < parts.count - 1 || directory {
                guard !leaves.contains(key) else { throw InspectionFailure.unsafe }
                parents.insert(key)
            } else {
                guard !parents.contains(key) else { throw InspectionFailure.unsafe }
                leaves.insert(key)
            }
        }
        let mac = !pi && parts.first == "__MACOSX"
        if mac && directory { return }
        let actual = Array(parts.dropFirst(mac ? 1 : 0))
        guard let first = actual.first, root == nil || root == first else { throw InspectionFailure.unsafe }
        root = first
        if directory { return }
        let relative = actual.dropFirst().joined(separator: "/")
        if !pi, let last = actual.last, last.hasPrefix("._") {
            try Self.appleDouble(contents)
            guard !actual.dropLast().contains(where: { $0.hasPrefix("._") }),
                  actual.count >= 2, last.count > 2 else { throw InspectionFailure.unsafe }
            let target = (actual.dropLast() + [String(last.dropFirst(2))]).joined(separator: "/")
            guard metadata.insert(target).inserted else { throw InspectionFailure.unsafe }
            return
        }
        guard !mac, !relative.isEmpty else { throw InspectionFailure.unsafe }
        guard files.count < 2048 else { throw InspectionFailure.limit }
        let signatures: [[UInt8]] = [[80,75,3,4], [80,75,5,6], [31,139], [55,122,188,175,39,28],
                                      [82,97,114,33], [66,90,104], [253,55,122,88,90,0]]
        guard !signatures.contains(where: { contents.starts(with: $0) }),
              !contents.dropFirst(257).starts(with: "ustar".utf8),
              ![".zip",".tar",".gz",".tgz",".bz2",".xz",".7z",".rar",".age"].contains(where: relative.lowercased().hasSuffix)
        else { throw InspectionFailure.unsafe }
        if relative == manifestName {
            guard contents.count <= 256 * 1024 else { throw InspectionFailure.manifest }
            manifest = contents
        }
        var preview: String?
        if !opaque && previewBudget > 0 && [".txt", ".json", ".log", ".jsonl", ".ips", ".crash"].contains(where: relative.lowercased().hasSuffix) {
            let sample = contents.prefix(min(16384, previewBudget))
            if !sample.contains(0) {
                let text = String(decoding: sample, as: UTF8.self)
                preview = String(text.unicodeScalars.filter {
                    $0 == "\n" || $0 == "\t" || !CharacterSet.controlCharacters.contains($0)
                })
                previewBudget -= sample.count
            }
        }
        files[relative] = Member(size: contents.count, digest: SHA256.hash(data: contents).hex, preview: preview)
    }

    private static func appleDouble(_ bytes: Data) throws {
        guard (26...mib).contains(bytes.count), bytes.starts(with: [0, 5, 22, 7, 0, 2, 0, 0]) else {
            throw InspectionFailure.unsafe
        }
        func number(_ position: Int, _ size: Int = 4) -> Int {
            bytes[position..<position+size].reduce(0) { $0 * 256 + Int($1) }
        }
        let count = number(24, 2)
        guard (1...2).contains(count), bytes.count >= 26 + 12 * count else { throw InspectionFailure.unsafe }
        var identifiers = Set<Int>()
        var boundary = 26 + 12 * count
        for index in 0..<count {
            let entry = 26 + index * 12
            let kind = number(entry), offset = number(entry + 4), length = number(entry + 8)
            guard [2, 9].contains(kind), identifiers.insert(kind).inserted,
                  offset >= boundary, offset + length <= bytes.count else { throw InspectionFailure.unsafe }
            boundary = offset + length
        }
        guard boundary == bytes.count else { throw InspectionFailure.unsafe }
    }

    func checkMetadata() throws {
        guard metadata.isSubset(of: seen) else { throw InspectionFailure.unsafe }
    }

    // Raw deflate for ZIP, gzip wrapper with CRC and length verification for TAR.
    func expand(_ input: Data, gzip: Bool, maximum: Int) throws -> Data {
        var stream = z_stream()
        guard inflateInit2_(&stream, gzip ? 31 : -15, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK
        else { throw InspectionFailure.unsupported }
        defer { inflateEnd(&stream) }
        var out = Data()
        var buffer = [UInt8](repeating: 0, count: 65536)
        try input.withUnsafeBytes { raw in
            stream.next_in = UnsafeMutablePointer(mutating: raw.bindMemory(to: UInt8.self).baseAddress)
            stream.avail_in = uInt(input.count)
            while true {
                try checkpoint()
                let status = buffer.withUnsafeMutableBufferPointer { p in
                    stream.next_out = p.baseAddress
                    stream.avail_out = uInt(p.count)
                    return inflate(&stream, Z_NO_FLUSH)
                }
                let n = buffer.count - Int(stream.avail_out)
                guard n <= maximum - out.count, out.count + n <= max(Self.mib, Int(stream.total_in) * 500)
                else { throw InspectionFailure.limit }
                out.append(contentsOf: buffer.prefix(n))
                if status == Z_STREAM_END { break }
                guard status == Z_OK, n > 0 else { throw InspectionFailure.unsafe }
            }
        }
        let tail = input.dropFirst(Int(stream.total_in))
        guard tail.isEmpty || (gzip && tail.allSatisfy({ $0 == 0 })) else { throw InspectionFailure.unsafe }
        return out
    }

    mutating func tar(_ input: Data) throws {
        let bytes = try expand(input, gzip: true, maximum: 264 * Self.mib)
        var offset = 0
        while offset + 512 <= bytes.count {
            try checkpoint()
            let header = Array(bytes[offset..<offset+512])
            if header.allSatisfy({ $0 == 0 }) {
                guard bytes.count % 512 == 0, bytes.count - offset >= 1024,
                      bytes[offset...].allSatisfy({ $0 == 0 }) else { throw InspectionFailure.unsafe }
                return
            }
            func field(_ start: Int, _ length: Int) throws -> String {
                let raw = header[start..<start+length]
                let value = raw.prefix { $0 != 0 }
                guard raw.dropFirst(value.count).allSatisfy({ $0 == 0 || $0 == 32 }),
                      let s = String(bytes: value, encoding: .utf8) else { throw InspectionFailure.unsafe }
                return s
            }
            func octal(_ start: Int, _ length: Int) throws -> Int {
                let raw = try field(start, length).trimmingCharacters(in: CharacterSet(charactersIn: " "))
                guard raw.utf8.allSatisfy({ (48...55).contains($0) }), let number = Int(raw, radix: 8)
                else { throw InspectionFailure.unsafe }
                return number
            }
            let sum = header.enumerated().reduce(0) { $0 + (148..<156 ~= $1.offset ? 32 : Int($1.element)) }
            let size = try octal(124, 12)
            let directory = header[156] == 53
            guard try octal(148, 8) == sum, try octal(100, 8) & 0o7000 == 0,
                  [0, 48, 53].contains(header[156]), try field(157, 100).isEmpty,
                  header[257..<262].elementsEqual("ustar".utf8),
                  size <= min(remaining, 64 * Self.mib) else { throw InspectionFailure.unsafe }
            let prefix = try field(345, 155)
            let component = try field(0, 100)
            guard !component.isEmpty else { throw InspectionFailure.unsafe }
            let path = (prefix.isEmpty ? "" : prefix + "/") + component
            offset += 512
            let end = offset + size
            let next = offset + ((size + 511) / 512) * 512
            guard next <= bytes.count, bytes[end..<next].allSatisfy({ $0 == 0 }) else { throw InspectionFailure.unsafe }
            try add(path, directory: directory, contents: bytes.subdata(in: offset..<end), pi: true)
            offset = next
        }
        throw InspectionFailure.unsafe
    }
}

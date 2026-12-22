import Foundation
import zlib

private struct ZIP {
    let data: Data

    func word(_ offset: Int, _ length: Int = 2) throws -> Int {
        guard offset >= 0, offset + length <= data.count else { throw InspectionFailure.unsafe }
        var n = 0
        for i in 0..<length { n |= Int(data[offset + i]) << (8 * i) }
        return n
    }

    func extras(_ start: Int, _ end: Int) throws {
        var cursor = start
        while cursor < end {
            let kind = try word(cursor)
            let length = try word(cursor + 2)
            // Timestamps and Unix ownership fields are never restored.
            guard [0x5455, 0x5855, 0x7855, 0x7875, 0x000a].contains(kind),
                  cursor + 4 + length <= end else { throw InspectionFailure.unsafe }
            cursor += 4 + length
        }
    }
}

extension ArchiveReader {
    mutating func zip(_ bytes: Data, standard: Bool = false) throws {
        let z = ZIP(data: bytes)
        let end = bytes.count - 22
        guard try z.word(end, 4) == 0x06054b50, try z.word(end + 4, 4) == 0,
              try z.word(end + 20) == 0 else { throw InspectionFailure.unsafe }
        let count = try z.word(end + 10)
        let central = try z.word(end + 16, 4)
        guard count > 0, count <= (standard ? 129 : 4096), try z.word(end + 8) == count,
              try central + z.word(end + 12, 4) == end else { throw InspectionFailure.unsafe }
        var cursor = central
        var local = 0
        for _ in 0..<count {
            try checkpoint()
            guard cursor + 46 <= end, try z.word(cursor, 4) == 0x02014b50,
                  try z.word(cursor + 34) == 0, try z.word(cursor + 42, 4) == local,
                  local + 30 <= central, try z.word(local, 4) == 0x04034b50,
                  bytes[local+4..<local+14] == bytes[cursor+6..<cursor+16]
            else { throw InspectionFailure.unsafe }
            let flags = try z.word(cursor + 8)
            let method = try z.word(cursor + 10)
            let crc = try z.word(cursor + 16, 4)
            let compressed = try z.word(cursor + 20, 4)
            let size = try z.word(cursor + 24, 4)
            let length = try z.word(cursor + 28)
            let mode = try z.word(cursor + 40)
            let start = cursor + 46
            let nameEnd = start + length
            let next = try nameEnd + z.word(cursor + 30)
            let payload = try local + 30 + length + z.word(local + 28)
            let stop = payload + compressed
            guard length > 0, length <= 1024, next <= end, stop <= central,
                  try z.word(cursor + 32) == 0, try z.word(local + 26) == length,
                  bytes[start..<nameEnd] == bytes[local+30..<local+30+length],
                  let name = String(data: bytes[start..<nameEnd], encoding: .utf8),
                  method == 8 || method == 0, flags & ~0x80e == 0, mode & 0o7000 == 0,
                  size <= min(remaining, 64 * Self.mib)
            else { throw InspectionFailure.unsafe }
            let directory = name.hasSuffix("/")
            if standard {
                guard !directory, size <= (name == "manifest.json" ? 262144 : 8388608),
                      size <= remaining - 224 * Self.mib else { throw InspectionFailure.limit }
                if name != "manifest.json" { try StandardReport.validate(path: name) }
            }
            // The low DOS attribute byte must not contradict a regular file or identify a volume or device.
            let attributes = bytes[cursor + 38]
            guard attributes & 0x48 == 0, directory || attributes & 0x10 == 0,
                  mode & 0o170000 == 0 || mode & 0o170000 == (directory ? 0o040000 : 0o100000),
                  !directory || size == 0 else { throw InspectionFailure.unsafe }
            try z.extras(nameEnd, next)
            try z.extras(local + 30 + length, payload)
            let declaration = bytes[cursor+16..<cursor+28]
            let header = bytes[local+14..<local+26]
            if flags & 8 != 0 {
                guard header == declaration || header.allSatisfy({ $0 == 0 }) else { throw InspectionFailure.unsafe }
                let descriptor = try z.word(stop, 4) == 0x08074b50 ? stop + 4 : stop
                guard descriptor + 12 <= central, bytes[descriptor..<descriptor+12] == declaration
                else { throw InspectionFailure.unsafe }
                local = descriptor + 12
            } else {
                guard header == declaration else { throw InspectionFailure.unsafe }
                local = stop
            }
            let body = bytes.subdata(in: payload..<stop)
            let data = method == 8 ? try expand(body, gzip: false, maximum: size) : body
            let checksum = data.withUnsafeBytes { raw in
                crc32(0, raw.bindMemory(to: UInt8.self).baseAddress, uInt(raw.count))
            }
            guard data.count == size, checksum == crc else { throw InspectionFailure.unsafe }
            try add(standard ? "bundle/" + name : name, directory: directory, contents: data, pi: standard, opaque: standard)
            cursor = next
        }
        guard cursor == end, local == central else { throw InspectionFailure.unsafe }
        try checkMetadata()
    }
}

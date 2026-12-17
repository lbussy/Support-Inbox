import Foundation
import IntakePersistence

// All v1 values are printable ASCII strings, positive integers, or null.
// Decode keys before insertion. General dictionary decoders can discard duplicates.
private struct ObjectReader {
    enum Value { case text(String), number(Int), null }
    private var bytes: ArraySlice<UInt8>
    private let invalid = VerificationError.malformedReceipt

    init(_ raw: Data) throws {
        guard raw.count <= 16384 else { throw VerificationError.limit }
        bytes = Array(raw)[...]
    }

    private mutating func take(_ byte: UInt8) -> Bool {
        while let b = bytes.first, [9, 10, 13, 32].contains(b) { bytes.removeFirst() }
        guard bytes.first == byte else { return false }
        bytes.removeFirst()
        return true
    }

    private mutating func string() throws -> String {
        guard take(34) else { throw invalid }
        var result = [UInt8]()
        while var b = bytes.popFirst() {
            if b == 34 { return String(decoding: result, as: UTF8.self) }
            if b == 92 {
                guard let escape = bytes.popFirst() else { throw invalid }
                switch escape {
                case 34, 47, 92: b = escape
                case 117:
                    let digits = bytes.prefix(4)
                    guard digits.count == 4, digits.allSatisfy({ $0.isHex }),
                          let value = UInt8(String(decoding: digits, as: UTF8.self), radix: 16)
                    else { throw invalid }
                    bytes = bytes.dropFirst(4)
                    b = value
                default: throw invalid
                }
            }
            guard (32...126).contains(b) else { throw invalid }
            result.append(b)
        }
        throw invalid
    }

    mutating func parse() throws -> [String: Value] {
        guard take(123) else { throw invalid }
        var fields = [String: Value]()
        repeat {
            let name = try string()
            guard fields.count < 14, fields[name] == nil, take(58) else { throw invalid }
            if take(110) {
                guard bytes.starts(with: "ull".utf8) else { throw invalid }
                bytes = bytes.dropFirst(3)
                fields[name] = .null
            } else if bytes.first == 34 {
                fields[name] = .text(try string())
            } else {
                let digits = bytes.prefix { (48...57).contains($0) }
                guard digits.first != 48, let n = Int(String(decoding: digits, as: UTF8.self))
                else { throw invalid }
                bytes = bytes.dropFirst(digits.count)
                fields[name] = .number(n)
            }
        } while take(44)
        guard take(125), !take(0), bytes.isEmpty, fields.count == 14 else { throw invalid }
        return fields
    }
}

private extension UInt8 {
    var isHex: Bool { (48...57).contains(self) || (65...70).contains(self) || (97...102).contains(self) }
}

extension String {
    func matches(_ pattern: String) -> Bool {
        range(of: "\\A" + pattern + "\\z", options: .regularExpression) != nil
    }
}

struct Receipt {
    let caseID, artifact, key, filename, encryptedHash, archiveHash: String
    let encryptedSize, archiveSize: Int
    private(set) var issue: String?
    private(set) var appVersion: String?

    init(_ data: Data, project: Project) throws {
        var reader = try ObjectReader(data)
        let fields = try reader.parse()
        let invalid = VerificationError.malformedReceipt
        func text(_ name: String, _ pattern: String? = nil) throws -> String {
            guard case let .text(value) = fields[name],
                  pattern.map({ value.matches($0) }) ?? true else { throw invalid }
            return value
        }
        func number(_ name: String, _ maximum: Int) throws -> Int {
            guard case let .number(value) = fields[name], value <= maximum else { throw invalid }
            return value
        }
        _ = try number("schema_version", 1)
        guard try text("project_id") == project.rawValue else { throw invalid }
        caseID = try text("case_id", "[0-9A-HJKMNP-TV-Z]{4}(-[0-9A-HJKMNP-TV-Z]{4}){2}")
        artifact = try text("artifact_id", "[0-9a-f]{32}")
        encryptedHash = try text("encrypted_sha256", "[0-9a-f]{64}")
        archiveHash = try text("archive_sha256", "[0-9a-f]{64}")
        filename = try text("encrypted_filename")
        guard filename == "\(project.rawValue)-support-\(caseID)-\(artifact).\(project.archive).age"
        else { throw invalid }
        let stamp = try text("created_at_utc", "[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z")
        switch project {
        case .wsprrypi:
            encryptedSize = try number("encrypted_size", 134217728)
            archiveSize = try number("archive_size", 67108864)
            key = try text("bundle_encryption_key_id", "wsprrypi-bundle-[0-9]{4}-[0-9]{2}")
            let name = try text("archive_filename")
            guard name.count <= 255, name.hasSuffix(".tar.gz"), !name.contains("/"), !name.contains("\\"),
                  try text("upload_state") == "encrypted_artifact_downloaded" else { throw invalid }
            if case .null = fields["issue_url"] { break }
            issue = try text("issue_url", "https://github\\.com/WsprryPi/WsprryPi/issues/[1-9][0-9]{0,9}")
        case .qrssmac:
            encryptedSize = try number("encrypted_size", Int(project.encryptedLimit))
            archiveSize = try number("archive_size", encryptedSize - 1)
            key = try text("bundle_encryption_key_id", "qrssmac-bundle-[0-9]{4}-(0[1-9]|1[0-2])")
            appVersion = try text("app_version")
            guard try text("schema") == "qrssmac.support.receipt", try text("archive_format") == "zip",
                  try (1...128).contains(text("app_version").count), Self.timestamp(stamp) else { throw invalid }
        }
    }

    static func timestamp(_ stamp: String) -> Bool {
        guard stamp.matches("[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z") else { return false }
        let n = stamp.split { !$0.isNumber }.compactMap { Int($0) }
        guard n.count == 6, n[0] > 0, (1...12).contains(n[1]), n[3] < 24, n[4] < 60, n[5] < 60
        else { return false }
        let leap = n[0] % 4 == 0 && (n[0] % 100 != 0 || n[0] % 400 == 0)
        return (1...[31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][n[1]-1]).contains(n[2])
    }
}

public enum InvitationBinding {
    public static func check(_ bytes: Data, caseID: String, artifact: String) throws {
        let receipt = try Receipt(bytes, project: .wsprrypi)
        guard receipt.issue == nil, receipt.caseID == caseID, receipt.artifact == artifact
        else { throw VerificationError.binding }
    }
}

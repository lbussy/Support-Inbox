import Foundation

/// Local archive policy only. A definition never grants delivery or key access.
public struct StandardReport: Sendable {
    public let id: String
    public let revision: Int
    public let displayName: String
    public let maxArchiveBytes: Int
    public var inventoryOnly: Bool { rules == nil }
    private let rules: [String: Rule]?
    private struct Rule: Sendable {
        let required: Bool
        let limit: Int
    }

    private static func document(_ data: Data) throws -> Value {
        guard data.count <= 262144, String(data: data, encoding: .utf8) != nil else {
            throw InspectionFailure.manifest
        }
        var parser = Document(bytes: Array(data)[...])
        let result = try parser.parse()
        guard !parser.take(0), parser.bytes.isEmpty else { throw InspectionFailure.manifest }
        return result
    }

    static func validate(path: String) throws {
        let parts = try ArchiveReader.parts(path)
        guard path.utf8.count <= 240, parts.count <= 8,
            parts.first?.lowercased() != "manifest.json",
            parts.allSatisfy({
                $0.wholeMatch(of: /[A-Za-z0-9_-][A-Za-z0-9_.-]{0,63}/) != nil && !$0.hasSuffix(".")
            }),
            ![".zip", ".tar", ".gz", ".tgz", ".bz2", ".xz", ".7z", ".rar", ".age"].contains(
                where: path.lowercased().hasSuffix)
        else { throw InspectionFailure.unsafe }
    }

    public init(definition: Data) throws {
        let fields = try Self.document(definition).fields(
            "schemaVersion id revision displayName profile archive maxArchiveBytes", optional: "files")
        let reserved = [
            "wsprrypi", "qrssmac", "inbox", "archived", "projects", "settings", "quarantine", "pending", "all",
            "allprojects", "needsreview", "resolved", "branding", "configuration",
        ]
        guard fields["schemaVersion"]?.number == 1,
            fields["profile"]?.text == "standard-report-v1", fields["archive"]?.text == "zip",
            let id = fields["id"]?.text, id.wholeMatch(of: /[a-z][a-z0-9-]{0,47}/) != nil,
            !reserved.contains(id.replacingOccurrences(of: "-", with: "")),
            let label = fields["displayName"]?.text,
            label.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9 ._-]{0,63}/) != nil,
            !label.hasSuffix(" "), !reserved.contains(label.lowercased().filter { $0.isLetter || $0.isNumber }),
            let revision = fields["revision"]?.number, (1...2_147_483_647).contains(revision),
            let maximum = fields["maxArchiveBytes"]?.number, (1...8_388_608).contains(maximum)
        else { throw InspectionFailure.manifest }
        self.id = id
        self.revision = revision
        displayName = label
        maxArchiveBytes = maximum
        guard let files = fields["files"] else {
            rules = nil
            return
        }
        guard let list = files.list, (1...128).contains(list.count) else { throw InspectionFailure.limit }
        var result = [String: Rule]()
        var prefixes = [String: String]()
        for item in list {
            let entry = try item.fields("path required maxBytes")
            guard let path = entry["path"]?.text, result[path] == nil,
                let required = entry["required"]?.flag,
                let limit = entry["maxBytes"]?.number, (1...8_388_608).contains(limit)
            else { throw InspectionFailure.manifest }
            try Self.validate(path: path)
            var prefix = ""
            for part in path.split(separator: "/") {
                prefix += (prefix.isEmpty ? "" : "/") + part
                if let prior = prefixes.updateValue(prefix, forKey: prefix.lowercased()), prior != prefix {
                    throw InspectionFailure.unsafe
                }
            }
            result[path] = Rule(required: required, limit: limit)
        }
        guard result.values.contains(where: { $0.required }),
            result.keys.allSatisfy({ path in !result.keys.contains { $0.hasPrefix(path + "/") } })
        else { throw InspectionFailure.manifest }
        rules = result
    }

    /// Returns only the verified payload count. No previews or payloads escape.
    public func inspect(zip: Data) throws -> Int {
        guard zip.count <= maxArchiveBytes else { throw InspectionFailure.limit }
        var reader = ArchiveReader(pi: true)
        try reader.zip(Data(zip), standard: true)
        guard let manifest = reader.manifest else { throw InspectionFailure.manifest }
        let fields = try Self.document(manifest).fields("projectID formatVersion files")
        guard fields["projectID"]?.text == id, fields["formatVersion"]?.number == 1,
            let list = fields["files"]?.list, (1...128).contains(list.count),
            list.count + 1 == reader.files.count
        else { throw InspectionFailure.manifest }
        var seen = Set<String>()
        for item in list {
            try reader.checkpoint()
            let entry = try item.fields("path bytes sha256")
            guard let path = entry["path"]?.text, path != "manifest.json",
                seen.insert(path).inserted, let member = reader.files[path],
                member.size == entry["bytes"]?.number, member.digest == entry["sha256"]?.text,
                rules == nil || member.size <= (rules?[path]?.limit ?? -1)
            else { throw InspectionFailure.manifest }
        }
        if let rules {
            for (path, rule) in rules where rule.required && !seen.contains(path) {
                throw InspectionFailure.manifest
            }
        }
        try reader.checkpoint()
        return seen.count
    }
}

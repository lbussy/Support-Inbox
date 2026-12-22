#!/bin/bash
# Run under network denial with disposable producer fixtures. Only the debug probe runs.
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
work=$(mktemp -d /private/tmp/inbox-upgrade.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
cat > "$work/Seed.swift" <<'SWIFT'
import Foundation
@main struct Seed {
    static func main() throws {
        let vault = try Vault(root: URL(fileURLWithPath: CommandLine.arguments[1]))
        let db = try vault.database()
        let version = Int(CommandLine.arguments[2])!
        try db.migrate(Array(Database.steps.prefix(version)))
        try db.run("UPDATE projects SET enabled=0 WHERE id='qrssmac'")
        try db.run("PRAGMA wal_checkpoint(TRUNCATE)")
    }
}
SWIFT
swiftc -swift-version 6 -parse-as-library -module-cache-path "$work/cache" \
    Packages/IntakePersistence/Sources/IntakePersistence/*.swift "$work/Seed.swift" -o "$work/seed"
for version in 1 2 3; do
    "$work/seed" "$work/$version" "$version"
    INBOX_TEST_UPGRADE="$work/$version/Database/support-inbox.sqlite" "$1" --check-external-projects
done

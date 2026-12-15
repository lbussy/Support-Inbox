# Support Inbox

Support Inbox is a native macOS menu bar utility for reviewing diagnostic submissions from WsprryPi and QRSSMac. The maintainer’s Mac would verify encrypted artifacts, decrypt them with explicit approval, and inspect their contents. The upload service must independently limit remote storage use while the Mac is offline.

## Current status

The [verification package](docs/cryptographic-validation.md) checks synthetic encrypted submissions from both projects through authenticated decryption and archive hashing. Archive inspection, live credentials, and automatic intake remain outside the sample app.

The [local coordinator](docs/data-model.md) persists synthetic jobs, file markers, and processing history. The [macOS development build](docs/development.md) opens Needs Review with six synthetic cases across the inbox. The menu bar, search, settings, and simulated checks are available for local evaluation. The [contracts](Contracts/README.md) and [offline tests](Tests/Contracts/README.md) document and exercise synthetic submissions from both projects. The proposed architecture uses Cloudflare Workers Free for bounded upload coordination and Dropbox for temporary encrypted storage. The Mac can be offline during intake. The design preserves anonymous reporting, local export, and project-specific validation while targeting $0 additional recurring infrastructure expense.

To try another project, follow the [worked sample integration](docs/development.md#adapt-the-sample-inbox-to-another-project).

See the [documentation index](docs/README.md), [implementation plan](docs/implementation-plan.md), [architecture](docs/architecture.md), [threat model](docs/threat-model.md), [roadmap](ROADMAP.md), and [security guidance](SECURITY.md).

## Research handoff

The single-request streaming experiment exceeded the Cloudflare Free CPU budget. Bounded upload sessions remain unqualified. This repository contains engineering notes and an offline development lab. No production intake service or application release is available.

- [Producer contracts, security requirements, and recovery](docs/wsprrypi-qualification.md)
- [Benchmark methodology, results, and qualification gates](docs/qualification-evidence.md)
- [Sanitized local measurements](docs/local-qualification.csv)
- [Run the isolated qualification lab](Development/Qualification/README.md)
- [Source fingerprints and preservation decisions](docs/qualification-inventory.md)

The original experimental worktree is unnecessary for local qualification. No deployment or production activation is authorized.

## Development planning

Use the [implementation prompt](docs/development/implementation-prompt.md) with the complete plan for a separately authorized assignment. Phase 5, archive inspection and project profiles, requires separate authorization. See the [phase TODO list](TODO.md).

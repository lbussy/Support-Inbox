# Support Inbox

Support Inbox is a proposed native macOS menu bar utility for reviewing diagnostic submissions from WsprryPi and QRSSMac. The maintainer’s Mac would verify encrypted artifacts, decrypt them with explicit approval, and inspect their contents. The upload service must independently limit remote storage use while the Mac is offline.

## Current status

Phases 0 and 1 are complete. The [contracts](Contracts/README.md) and [offline tests](Tests/Contracts/README.md) document and exercise synthetic submissions from both projects. The proposed architecture uses Cloudflare Workers Free for bounded upload coordination and Dropbox for temporary encrypted storage. The Mac can be offline during intake. The design preserves anonymous reporting, local export, and project-specific validation while targeting $0 additional recurring infrastructure expense.

See the [documentation index](docs/README.md), [implementation plan](docs/implementation-plan.md), [architecture](docs/architecture.md), [threat model](docs/threat-model.md), [roadmap](ROADMAP.md), and [security guidance](SECURITY.md).

## Research handoff

The single-request streaming experiment exceeded the Cloudflare Free CPU budget. Bounded upload sessions remain unqualified. This repository contains engineering notes and an offline development lab. No application or public intake service is available here.

- [Producer contracts, security requirements, and recovery](docs/wsprrypi-qualification.md)
- [Benchmark methodology, results, and qualification gates](docs/qualification-evidence.md)
- [Sanitized local measurements](docs/local-qualification.csv)
- [Run the isolated qualification lab](Development/Qualification/README.md)
- [Source fingerprints and preservation decisions](docs/qualification-inventory.md)

The original experimental worktree is unnecessary for local qualification. No deployment or production activation is authorized.

## Development planning

Use the [implementation prompt](docs/development/implementation-prompt.md) with the complete plan for a separately authorized assignment. Phase 2, the native macOS application foundation, is the next proposed step. See the [phase TODO list](TODO.md).

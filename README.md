# Support Inbox

Support Inbox is a proposed native macOS menu bar utility for reviewing diagnostic submissions from WsprryPi and QRSSMac. The maintainer’s Mac would verify encrypted artifacts, decrypt them with explicit approval, and inspect their contents. The upload service must independently limit remote storage use while the Mac is offline.

## Research handoff

The single-request streaming experiment exceeded the Cloudflare Free CPU budget. Bounded upload sessions remain unqualified. This repository contains engineering notes and an offline development lab. No application or public intake service is available here.

- [Producer contracts, security requirements, and recovery](docs/wsprrypi-qualification.md)
- [Benchmark methodology, results, and qualification gates](docs/qualification-evidence.md)
- [Sanitized local measurements](docs/local-qualification.csv)
- [Run the isolated qualification lab](Development/Qualification/README.md)
- [Source fingerprints and preservation decisions](docs/qualification-inventory.md)

The original experimental worktree is unnecessary for local qualification. Verify durable preservation of the repository changes before separately authorizing any retirement. No deployment or production activation is authorized.

## Development planning

The [implementation prompt](docs/development/implementation-prompt.md) describes the remaining Phase 0 work and the scope of later phases. Use it with the separately supplied comprehensive implementation plan.

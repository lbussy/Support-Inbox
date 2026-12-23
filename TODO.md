# Support Inbox TODO

▧ Open · ⏳ In progress · ✅ Complete

| Phase | Status | Work |
|---:|:---:|---|
| 1 | ✅ | Repository initialization and source reconciliation |
| 2 | ✅ | Contracts, threat model, and synthetic test infrastructure |
| 3 | ✅ | Native macOS application foundation |
| 4 | ✅ | Local persistence and processing coordinator |
| 5 | ✅ | Cryptographic verification |
| 6 | ✅ | Archive inspection and project profiles |
| 7 | ✅ | Dropbox discovery and read-only intake |
| 8 | ✅ | Cloudflare upload coordination and storage qualification closed here. Follow-up moved to WsprryPi. |
| 9 | ✅ | WsprryPi producer integration |
| 10 | ✅ | [WsprryPi controlled beta with issue and PIN submissions](docs/phase-8-1-10-gate-j.md#activation-result) |
| 11 | ✅ | [Issue and PIN intake](docs/decisions/ADR-027.md) |
| 12 | ✅ | [Live WsprryPi inbox on macOS](docs/development.md#use-the-wsprrypi-inbox) |
| 13 | ✅ | [Show one macOS pop-up when an inbox check detects new WsprryPi packets ready for inspection](docs/development.md#new-packet-alerts) |
| 14 | ✅ | [Permanent archive containment](docs/decisions/ADR-028.md) |
| 15 | ✅ | [Retention, cleanup, and maintenance](docs/development/phase-15-prompt.md) |
| 16 | ✅ | [Add apps without rebuilding using one Dropbox folder per app, monitor encrypted submissions, and import optional Branding and Configuration through Reload Definitions](docs/implementation-plan.md#phase-16--external-application-definitions) · [Implementation prompt](docs/development/phase-16-prompt.md) · [Design and acceptance cases](docs/development/application-definitions-plan.md) |
| 17 | ✅ | [Clean up engineering documentation and write a getting-started guide for prospective adopters](docs/development/phase-17-prompt.md) |
| 18 | ✅ | Release qualification |

### Post-release

- ▧ Phase 19 — Provision and qualify QRSSMac, integrate encrypted submissions, and verify isolation and limits during combined operation.
- ▧ [Phase 20](docs/development/phase-20-plan.md) · [Implementation prompt](docs/development/phase-20-prompt.md) — Generalize the upload client and Cloudflare Worker for [Standard Report](Contracts/Standard/README.md) applications. Write and test an end-to-end guide that takes a developer from fresh Cloudflare and Dropbox accounts to reviewing an encrypted submission from their own app in Support Inbox.
  - Cover Worker deployment, Dropbox app permissions and folder sync, secrets, encryption keys, GitHub issue and PIN authorization, and storage limits enforced before upload.
  - Include a working client example and verify upload, receipt matching, decryption, and local export after a failed upload without relying on WsprryPi infrastructure.

[Roadmap](ROADMAP.md) · [Implementation plan](docs/implementation-plan.md)

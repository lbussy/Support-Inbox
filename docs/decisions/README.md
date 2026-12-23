# Architecture decision register

These statuses come from Section 22 of the [plan](../implementation-plan.md). Selected and required positions guide design. They do not establish implementation or live verification. Update the affected record when an owner decision or qualification result changes its status.

| Decision | Status | Dependent phase or milestone |
|---|---|---|
| [ADR-001 · Independent Support Inbox application](ADR-001.md) | Selected | 3 |
| [ADR-002 · Native Swift macOS implementation](ADR-002.md) | Selected for the Phase 3 shell | 3 |
| [ADR-003 · Project-specific validation profiles](ADR-003.md) | Selected | 2 |
| [ADR-004 · Local cryptographic verification](ADR-004.md) | Selected | 5 |
| [ADR-005 · Dropbox as temporary transport storage](ADR-005.md) | Selected | 7 |
| [ADR-006 · Cloudflare Workers Free constraint](ADR-006.md) | Required | 8 |
| [ADR-007 · SQLite local persistence](ADR-007.md) | Selected for Phase 4 | 4 |
| [ADR-008 · Keychain credential storage](ADR-008.md) | Selected | 5 and 7 |
| [ADR-009 · Age implementation and identity handling](ADR-009.md) | Selected for local verification, distribution open | 5 |
| [ADR-010 · Bounded multi-request upload transport](ADR-010.md) | Qualification required | 8 |
| [ADR-011 · Authenticated submission declaration](ADR-011.md) | Required, mechanism open | 2 and 8 |
| [ADR-012 · QRSSMac receipt schema](ADR-012.md) | Open | 2 and 19 |
| [ADR-013 · Dropbox application and permission boundaries](ADR-013.md) | Temporary WsprryPi grants verified | 7 and 8 |
| [ADR-014 · Archive inspection isolation](ADR-014.md) | In-memory isolation selected, process sandbox open | 6 |
| [ADR-015 · Maintenance and local submission actions](ADR-015.md) | Selected | 15 |
| [ADR-016 · macOS signing and distribution](ADR-016.md) | Personal local builds only | 18 |
| [ADR-017 · Repository software license](ADR-017.md) | Owner decision | Before licensing or distribution |
| [ADR-018 · GitHub integration](ADR-018.md) | Deferred | 9 or separate future scope |
| [ADR-019 · Project accounts and partitioned intake](ADR-019.md) | Local partitions, layout superseded by ADR-022 | 8 |
| [ADR-020 · WsprryPi-first qualification and beta cutover](ADR-020.md) | Controlled beta development exception approved, Gate G local integration complete | 8 and 9 |
| [ADR-021 · Cloudflare front end for GitHub-hosted APT releases](ADR-021.md) | Hosting split selected, routing proposed | Separate WsprryPi distribution work |
| [ADR-022 · One Dropbox App Folder per project](ADR-022.md) | Isolation reviewed, WsprryPi controlled beta only | 8 |
| [ADR-023 · Temporary WsprryPi qualification endpoint](ADR-023.md) | Temporary endpoint removed | 8 |
| [ADR-024 · WsprryPi controlled beta activation](ADR-024.md) | Controlled beta active | 10 |
| [ADR-025 · Shared Pi-side uploads](ADR-025.md) | Gate G complete, live deliveries verified, consent repair verified | 10 |
| [ADR-026 · Six-digit invitations and protocol eligibility](ADR-026.md) | Historical activation with zero allowances, superseded by ADR-027 | 10 (controlled activation) |
| [ADR-028 · All diagnostic content remains untrusted](ADR-028.md) | Selected | 14 and throughout retention |
| [ADR-027 · WsprryPi issue and PIN intake](ADR-027.md) | Storage risk accepted for both paths, [R19 closed](../archive/qualification/phase-8-1-10-qualification-r19.md#accepted-closeout), delivery verified, controlled exceptions accepted, [Gate J active](../archive/qualification/phase-8-1-10-gate-j.md#activation-result) | 11 |

## Owner decisions and working assumptions

Section 23 recommendations remain subject to owner direction and evidence. Resolve each before its dependent work.

| Decision | Starting position | Record | Needed by |
|---|---|---|---|
| Software license | Owner selection | [ADR-017](ADR-017.md) | Distribution |
| Minimum macOS version | macOS 14 development target, oldest runtime untested | [ADR-002](ADR-002.md) | 3 |
| Application bundle identifier | Local development identifier selected, distribution identifier open | [ADR-002](ADR-002.md) | 3 |
| Dropbox storage account | One App Folder per project, shared capacity | [ADR-022](ADR-022.md) | 8 |
| Existing Dropbox content migration | Preserve in place until explicitly authorized | [ADR-013](ADR-013.md) | Before migration |
| QRSSMac maximum upload size | Provisional 50 MiB pending evidence | [ADR-012](ADR-012.md) | 2 and 19 |
| Initial automatic decryption | Disabled | [ADR-009](ADR-009.md) | 5 |
| Automatic remote deletion | Disabled | [ADR-015](ADR-015.md) | 15 |
| GitHub integration | Deferred | [ADR-018](ADR-018.md) | 9 |
| Application distribution | Private maintainer application initially | [ADR-016](ADR-016.md) | 18 |
| Project enrollment | Compiled, reviewed project profiles initially | [ADR-003](ADR-003.md) | 2 |
| Legacy ZIP intake | Explicit manual import | [ADR-012](ADR-012.md) | 6 |
| Public upload mechanism | Bounded sessions pending qualification | [ADR-010](ADR-010.md) | 8 |
| Branding and icon | Separate native macOS design exercise | [ADR-002](ADR-002.md) | 3 |
| Remote storage budget | Provisional 200/250 MiB plus 50 MiB unallocated | [ADR-019](ADR-019.md) | 8 |

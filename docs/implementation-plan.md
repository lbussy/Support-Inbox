# Support Inbox — Comprehensive Implementation Plan

**WsprryPi target policy.** [ADR-027](decisions/ADR-027.md) supersedes manual issue selection and single-invitation limits for Phase 11. Earlier bounded-transport requirements remain historical or apply outside this scoped decision. Deployment has not changed.

**17 December 2026 · Owner decision for support submissions.** Do not check Dropbox account space, request a temporary quota grant, or require a fresh storage reading before opening intake, issuing invitations, or accepting submissions. This supersedes earlier preflight and admission instructions. Keep project limits and existing access controls. If Dropbox rejects a write, report the failure and preserve the local export.

**WsprryPi controlled beta update.** The deployed Worker no longer applies daily or cumulative submission limits to invitation or issue requests. Keep the historical counters, per-issue allowances, single-use PINs, expiry, guess limits, and per-artifact checks. Earlier references to daily slots and pair reservations describe previous policy. Generation 9 uses protocol 2 with a nonrestrictive required SemVer field (`0.0.0-0`). Option B passed controlled live verification with WsprryPi RC.2.4. [Gate J](archive/qualification/phase-8-1-10-gate-j.md#activation-result) enabled one automatic submission per valid open WsprryPi issue and up to five concurrent single-use PINs for follow-ups and private contacts.

> This plan incorporates the owner's selection of Option A for application-specific Cloudflare accounts, a proposed partition model for bounded public intake, and [one Dropbox App Folder per project](decisions/ADR-022.md). Its authorization status, checkout assumptions, and Section 27 prompt describe the initial handoff. See the [roadmap](../ROADMAP.md), [current execution prompt](development/implementation-prompt.md), and [preservation inventory](archive/qualification/qualification-inventory.md) for present status and replacements for the historical worktree. Source paths are relative to the named repository. No phase is authorized by this document.

- **Repository:** [lbussy/Support-Inbox](https://github.com/lbussy/Support-Inbox)
- **Application name:** Support Inbox
- **Primary platform:** macOS, Apple silicon
- **Initial supported projects:** WsprryPi and QRSSMac
- **Status:** Proposed architecture and implementation plan
- **Operating cost objective:** $0 incremental recurring infrastructure expense
- **Implementation authorization:** None at this time

---

# 1. Executive summary

Support Inbox will be a standalone, native macOS application for receiving, validating, organizing, and processing diagnostic support submissions from multiple software projects.

It will reside in the macOS menu bar, optionally launch at login, and monitor dedicated Dropbox intake locations for new submissions.

The application will provide a trusted, maintainer-controlled environment for expensive and security-sensitive operations, including cryptographic hash verification, authenticated decryption, archive inspection, diagnostic validation, and submission management.

Cloudflare Workers will remain responsible for lightweight authorization, abuse prevention, quota enforcement, upload coordination, and submission tracking within the Workers Free plan.

Dropbox will provide temporary encrypted storage and transport.

The architecture must allow reporters to submit diagnostics while the maintainer's Mac is offline. Processing will resume automatically when the Mac becomes available.

One Support Inbox application processes all projects. Each project deploys the same coordinator code in its own Cloudflare account and writes to its own Dropbox App Folder. New projects supply a reviewed validation profile, deployment configuration, credentials, and explicit resource limits.

---

# 2. Background and existing evidence

## 2.1 Why this project exists

WsprryPi's support intake qualification work investigated automatic encrypted diagnostic submission through Cloudflare Workers and Dropbox.

The primary constraints were:

- Preserve anonymous support reporting.
- Avoid exposing Dropbox credentials.
- Prevent unrestricted storage consumption.
- Enforce upload limits.
- Maintain independent cryptographic integrity verification.
- Preserve local diagnostic collection.
- Avoid recurring infrastructure charges.
- Keep private decryption keys under maintainer control.

The existing experimental architecture attempted to stream a complete encrypted archive through a Cloudflare Worker, validate its SHA-256 digest, and forward it into a controlled storage session.

The experiment demonstrated a significant CPU limitation.

## 2.2 Existing Cloudflare benchmark evidence

An isolated external benchmark was performed on December 13, 2026, using synthetic encrypted diagnostic data.

The benchmark used:

- A temporary experimental Cloudflare Worker.
- A private loopback storage consumer.
- An isolated SQLite-backed Durable Object.
- A protected temporary HTTP endpoint.
- No actual Dropbox storage.
- No production diagnostic submissions.

The temporary resources were removed following the experiment.

### Results

| Operation | 64 KiB CPU | 25 MiB CPU |
|---|---:|---:|
| Authorization | 3 ms | 1 ms |
| Upload | 4 ms | 234 ms |
| Completion | 2 ms | 1 ms |
| Private storage consumer | 0 ms | 124 ms |

The 25 MiB upload reported 658 ms of wall time and 234 ms of CPU time.

These measurements were subsequently verified against the original Cloudflare invocation logs.

The private storage consumer was separately instrumented. Its CPU consumption cannot safely be subtracted from the upload measurement.

Cloudflare permits occasional CPU overruns through runtime enforcement flexibility. A successful invocation does not demonstrate sustainable Free-plan operation.

The applicable Free-plan allowance is 10 ms of CPU per HTTP invocation.

References:

- [Cloudflare Workers limits](https://developers.cloudflare.com/workers/platform/limits/)
- [Cloudflare Workers pricing](https://developers.cloudflare.com/workers/platform/pricing/)
- [Workers invocation telemetry](https://developers.cloudflare.com/workers/observability/logs/workers-logs/)

## 2.3 Existing local optimization evidence

Additional isolated local experiments used Cloudflare's `workerd` runtime on Apple silicon with synthetic 25 MiB archives.

Approximate median batch-average local CPU consumption was:

| Stream chunk size | Controlled streaming | SHA-256 alone | Streaming with SHA-256 |
|---|---:|---:|---:|
| 4 KiB | 60.8 ms | 15.8 ms | 79.2 ms |
| 64 KiB | 29.2 ms | 9.2 ms | 37.5 ms |
| 256 KiB | 26.7 ms | 8.3 ms | 35.0 ms |

These measurements establish useful optimization relationships. They cannot predict Cloudflare production CPU consumption.

The findings indicate that removing SHA-256 verification alone is unlikely to establish reliable Free-plan operation for a JavaScript-controlled, single-request streaming intermediary.

## 2.4 Architectural decision arising from the investigation

Move independent end-to-end cryptographic verification to a trusted maintainer application.

Require enforceable pre-storage controls outside the two WsprryPi paths covered by [ADR-027](decisions/ADR-027.md).

The project must preserve this distinction throughout implementation.

**Local verification protects acceptance integrity. Pre-storage controls protect storage capacity. Local checks remain mandatory for every path.**

---

# 3. Existing project references

The following repositories contain the source material necessary to begin implementation.

They remain independent repositories with separate authorization and change boundaries.

## 3.1 WsprryPi

Repository:

[WsprryPi/WsprryPi](https://github.com/WsprryPi/WsprryPi)

Existing experimental worktree:

```text
WsprryPi (historical qualification worktree)
```

Branch:

```text
codex/support-intake-qualification
```

Reviewed base revision:

```text
69cc39dec7efee8e18c6ad6a4e6a35b23168ce43
```

Important experimental materials include untracked files. A fresh clone or checkout of the base revision alone will not reproduce all existing evidence.

### Required reference material

| Path | Purpose |
|---|---|
| AGENTS.md (`AGENTS.md`) | Repository boundaries |
| Qualification requirements (`docs/development/support-intake-qualification-prompt.md`) | Existing security and qualification requirements |
| Execution prompt (`docs/development/support-intake-qualification-execution-prompt.md`) | Existing implementation instructions |
| Production support issuer (`support/dropbox-issuer/`) | Dropbox submission implementation |
| Maintainer inspector (`scripts/maintainer/inspect_received_support_bundle.py`) | Receipt validation, decryption, and archive inspection |
| Experimental assessment (`support/dropbox-issuer/lab/ASSESSMENT.md`) | Architecture findings |
| Experimental results (`support/dropbox-issuer/lab/RESULTS.md`) | Local benchmark evidence |
| State and recovery (`support/dropbox-issuer/lab/STATE.md`) | Submission state and recovery |
| Resource budget (`support/dropbox-issuer/lab/BUDGET.md`) | Capacity analysis |
| Gate 2 report (`support/dropbox-issuer/lab/runs/g2-screen-01/report.md`) | External benchmark evidence |

Preserve these materials throughout Support Inbox development.

Do not copy private experimental fixtures, credentials, capabilities, or account-specific information into the new repository.

## 3.2 QRSSMac

Local repository:

```text
QRSSMac
```

Reviewed branch and revision:

```text
main
4bc7945
```

### Required reference material

| Path | Purpose |
|---|---|
| AGENTS.md (`AGENTS.md`) | Repository instructions |
| Diagnostic bundle documentation (`docs/diagnostic-bundles.md`) | Existing diagnostic behavior |
| Tester support guide (`docs/tester-support-guide.md`) | Current reporting workflow |
| DiagnosticBundleExport.swift (`macos/QRSSMacSwiftApp/Sources/DiagnosticBundleExport.swift`) | ZIP generation |
| DiagnosticManager.swift (`macos/QRSSMacSwiftApp/Sources/DiagnosticManager.swift`) | Diagnostic collection |
| SupportBundleManifest.swift (`macos/QRSSMacSwiftApp/Sources/SupportBundleManifest.swift`) | Existing manifest contract |
| MenuBarController.swift (`macos/QRSSMacSwiftApp/Sources/MenuBarController.swift`) | Native menu bar implementation |
| QRSSMacAgent.swift (`macos/QRSSMacSwiftApp/Agent/QRSSMacAgent.swift`) | Background application patterns |
| FtpCredentialBroker.swift (`macos/QRSSMacSwiftApp/Sources/FtpCredentialBroker.swift`) | Keychain implementation patterns |
| Manifest tests (`tests/support_bundle_manifest_tests.swift`) | Existing diagnostic contract tests |

QRSSMac currently creates ordinary ZIP archives through its native application.

No automated Dropbox diagnostic transport, external cryptographic receipt, or age encryption implementation was identified in the reviewed repository.

Existing operator-managed Dropbox transfers must remain available during migration.

---

# 4. Project goals

## 4.1 Primary goals

1. Provide a single native macOS application for multiple support intake projects.
2. Remain available through the macOS menu bar.
3. Support automatic discovery of pending Dropbox submissions.
4. Independently validate incoming diagnostic artifacts.
5. Preserve end-to-end encryption and maintainer-controlled decryption.
6. Treat all archives as permanently untrusted under [ADR-028](decisions/ADR-028.md).
7. Enforce bounded local and remote resource consumption.
8. Recover safely from application crashes, network outages, and interrupted operations.
9. Preserve the existing WsprryPi diagnostic receipt contract.
10. Support existing QRSSMac ZIP files while establishing a secure future submission format.
11. Maintain Cloudflare Workers Free compatibility.
12. Avoid mandatory recurring infrastructure expenses.
13. Provide comprehensible operational status and actionable failure information.
14. Maintain a reviewable, privacy-conscious local processing history.

## 4.2 Non-goals

The initial project will not:

- Replace Dropbox.
- Provide a general-purpose Dropbox client.
- Operate a publicly accessible server on the maintainer's Mac.
- Require inbound port forwarding.
- Require the maintainer's Mac to remain continuously online.
- Run diagnostic collection or radio hardware.
- Automatically execute uploaded scripts or binaries.
- Automatically install diagnostic content.
- Automatically modify reporter configurations.
- Automatically publish diagnostic information.
- Automatically create GitHub issues.
- Require paid Cloudflare infrastructure.
- Require a separate hosted database.
- Implement a generalized third-party plugin marketplace.
- Replace either project's native diagnostic collection implementation.
- Redesign either project's operator interface without separate authorization.

---

# 5. System architecture

**Option A — selected.** Each project owns its domain, public endpoints, Worker, and SQLite-backed Durable Object ledger. The Support Inbox repository maintains one reusable coordinator implementation. There is no central support Cloudflare account or cross-account reservation service. The Mac will report combined usage and can remain offline during intake. The historical milestone 7.3 rehearsal used a single ledger. The [local model](archive/qualification/option-a.md) now uses independent ledgers. The [WsprryPi controlled beta](archive/qualification/phase-8-1.md#live-invitation-verification) is deployed. Multi-project operation and unrestricted public intake remain unqualified.

| Cloudflare account | Planned responsibilities | Proposed Dropbox display path |
|---|---|---|
| WsprryPi | `wsprrypi.net`, proposed `apt.wsprrypi.net` redirects, and proposed `support.wsprrypi.net` intake | `/Apps/Support Bundle Intake/WsprryPi/Incoming/` |
| QRSSMac | Future domain, distribution, and support. Account creation deferred | `/Apps/QRSSMac Support/Incoming/` |

The [Gate C snapshot](archive/qualification/phase-7-authorization.md#wsprrypi-gate-c-snapshot) confirms the active WsprryPi zone and Free account. At inspection, the personal account hosted the beta issuer and neither proposed hostname appeared in the zone. Under [ADR-021](decisions/ADR-021.md), Cloudflare handles APT DNS, TLS, and redirects to GitHub-hosted releases. WsprryPi owns repository signing and must verify metadata and package paths separately. No APT Worker is assumed.

Deploy one project per configuration. Bind its project identity, endpoint, signing authority, ledger, provider grant, and allowed destination together. Reject another project's declarations, paths, and capabilities. Keep APT signing keys and publication permissions separate from diagnostic intake. Preserve the existing WsprryPi issuer until a separately authorized cutover. Domain moves, APT setup, and producer changes are outside this decision.

```text
 ┌──────────────────────┐       ┌──────────────────────┐
 │      WsprryPi        │       │       QRSSMac        │
 │                      │       │                      │
 │ Collect diagnostics  │       │ Collect diagnostics  │
 │ Generate TAR.GZ      │       │ Generate ZIP         │
 │ Encrypt archive      │       │ Encrypt archive      │
 │ Generate receipt     │       │ Generate receipt     │
 └──────────┬───────────┘       └──────────┬───────────┘
            │                              │
            ▼                              ▼
 ┌──────────────────────┐       ┌──────────────────────┐
 │ WsprryPi account     │       │ QRSSMac account      │
 │ Worker + ledger      │       │ Worker + ledger      │
 │ WsprryPi allocation  │       │ QRSSMac allocation   │
 └──────────┬───────────┘       └──────────┬───────────┘
            │     Bounded transfers        │
            └──────────────┬───────────────┘
                           │
                           ▼
              ┌─────────────────────────┐
              │        Dropbox          │
              │                         │
              │ Encrypted submissions   │
              │ Receipts                │
              │ Pending intake          │
              └────────────┬────────────┘
                           │
                   Outbound HTTPS
                           │
                           ▼
 ┌──────────────────────────────────────────────────────┐
 │                    Support Inbox                     │
 │                                                      │
 │  ┌────────────────┐      ┌────────────────────────┐  │
 │  │ Dropbox client │      │ Submission coordinator │  │
 │  └────────────────┘      └────────────────────────┘  │
 │                                                      │
 │  ┌────────────────┐      ┌────────────────────────┐  │
 │  │ Receipt checks │      │ Cryptographic checks   │  │
 │  └────────────────┘      └────────────────────────┘  │
 │                                                      │
 │  ┌────────────────┐      ┌────────────────────────┐  │
 │  │ WsprryPi       │      │ QRSSMac                │  │
 │  │ validator      │      │ validator              │  │
 │  └────────────────┘      └────────────────────────┘  │
 │                                                      │
 │  ┌────────────────┐      ┌────────────────────────┐  │
 │  │ SQLite ledger  │      │ macOS Keychain         │  │
 │  └────────────────┘      └────────────────────────┘  │
 │                                                      │
 │  Retained cases · Quarantine · Retention · Alerts     │
 └──────────────────────────────────────────────────────┘
```

## 5.1 Responsibility boundaries

| Responsibility | Owner |
|---|---|
| Diagnostic collection | Producing application |
| Reporter review and consent | Producing application |
| Encryption | Producing application |
| Receipt generation | Producing application |
| Authorization | Cloudflare |
| Public abuse prevention | Cloudflare |
| Remote resource reservation | Cloudflare |
| Transfer size enforcement | Qualified upload mechanism |
| Temporary storage | Dropbox |
| Submission discovery | Support Inbox |
| Independent hash verification | Support Inbox |
| Authenticated decryption | Support Inbox |
| Archive inspection | Support Inbox |
| Final acceptance | Support Inbox |
| Local retention | Support Inbox |
| Remote cleanup | No provider delete interface |
| Human support decisions | Maintainer |

---

# 6. Storage abuse prevention

The owner accepts residual Dropbox storage risk for automatic WsprryPi issue grants and maintainer-issued PINs under [ADR-027](decisions/ADR-027.md). Apply the bounded transport requirements below to other unattended public submissions. Phase 11 retains local limits, reporting, and recovery without requiring a remote byte ceiling.

## 6.1 Threat model

Assume an attacker can:

- Obtain publicly available client source code.
- Construct arbitrary HTTP requests.
- Ignore all client-side validation.
- Submit arbitrary filenames and file contents.
- Supply incorrect file sizes.
- Supply fabricated hashes.
- Replay authorization capabilities.
- Interrupt uploads at arbitrary points.
- Request multiple concurrent authorizations.
- Attempt unauthorized cross-project submissions.
- Send archives designed to exhaust local disk or memory.
- Consume Free-plan capacity through rejected requests.

Clients are untrusted.

Client-provided metadata can establish consistency when independently checked. It cannot establish reporter identity or benign intent.

## 6.2 Upload mechanism candidates

Three candidates should be evaluated before selecting the production transport.

| Candidate | Free-plan prospects | Storage enforcement | Recommendation |
|---|---|---|---|
| Direct temporary Dropbox upload links | Favorable | Insufficient until proven | Restricted fallback |
| Single-request controlled Worker streaming | Unfavorable based on existing evidence | Potentially enforceable | Optimization experiment only |
| Bounded multi-request Worker upload sessions | Promising but unqualified | Potentially enforceable | Preferred investigation |

### Preferred investigation — bounded upload sessions

The reporter divides the encrypted artifact into bounded transfer units.

Cloudflare authorizes each unit against a durable upload ledger and forwards it into a server-controlled Dropbox upload session.

Dropbox supports sequential upload sessions using `upload_session/start`, `upload_session/append_v2`, and `upload_session/finish`.

Reference: [Dropbox Files API](https://dropbox.github.io/SwiftyDropbox/api-docs/latest/Classes/FilesRoutes.html)

Initial candidate sizes:

- 128 KiB.
- 256 KiB.
- 512 KiB.
- 1 MiB.

The initial engineering preference is 256 KiB, pending qualification.

A 25 MiB submission would require 100 transfer requests at that size.

Each request must independently enforce:

- Valid project.
- Valid authorization.
- Valid submission identity.
- Correct expected offset.
- Correct expected length.
- Remaining byte allowance.
- Unexpired reservation.
- Permitted operation.
- Exclusive active transfer ownership.
- Bounded request processing.
- Explicit cancellation and timeout behavior.

The Worker must never expose Dropbox OAuth tokens or upload session identifiers to the reporter.

### Important optimization

The Worker no longer needs to calculate the ordinary SHA-256 of the entire encrypted archive.

The Mac performs that verification after downloading the stored object.

The intermediary must still establish actual transferred length and session consistency.

It must prevent an invalid suffix, truncated request, ambiguous retry, or concurrent upload from producing an accepted oversized object.

Where supported, Dropbox's per-call content hash checking should be evaluated as an additional transport safeguard.

## 6.3 Offset and retry handling

The upload ledger must atomically reserve the next permitted operation before contacting Dropbox.

A successful append advances the durable offset.

If the Worker loses the provider response:

1. Mark the operation uncertain.
2. Prevent further unrelated operations.
3. Reconcile the provider's reported offset using documented upload-session behavior.
4. Accept an already-applied operation only when the expected identity, offset, and consistency checks are satisfied.
5. Otherwise abandon or quarantine the session.

Retry handling must never blindly append the same bytes twice.

A lost final commit response must trigger metadata reconciliation against the exact reserved destination before any repeated commit attempt.

## 6.4 Unnamed session protection

An upload must remain uncommitted until:

- All expected transfer units have succeeded.
- Actual byte accounting matches the reservation.
- The expected final offset has been reached.
- The authorization remains valid.
- No unresolved transfer operation exists.
- The destination remains reserved exclusively for that submission.

Dropbox session expiration, abandoned-session behavior, and storage accounting must be independently verified during authorized provider qualification.

Dropbox documents a seven-day maximum upload-session lifetime. The shorter application authorization lifetime must remain independently enforceable.

## 6.5 Proposed initial resource limits

The table models a possible bounded public transport. Its daily totals and combined storage budget do not apply to the WsprryPi controlled beta. Retain the WsprryPi artifact and receipt validation limits. Direct Dropbox links cannot enforce actual byte counts before storage.

| Resource | Proposed initial limit |
|---|---:|
| WsprryPi encrypted artifact | 25 MiB |
| QRSSMac encrypted artifact | 50 MiB provisional |
| Receipt | 16 KiB maximum transport envelope |
| Global submissions per UTC day | 8 |
| Per-project submissions per UTC day | 6 |
| Active concurrent submissions | 2 |
| Active transfer operations per submission | 1 |
| Combined intake budget including unallocated reserve | 500 MiB |
| Submission authorization lifetime | 30 minutes |
| Maximum active upload lifetime | 60 minutes |
| Transfer retries | 3 per unit |
| Automated acceptance retries | 3 before review |
| Unmatched submission review | 14 days |

Existing receipt contracts may enforce stricter limits. Preserve those limits within the common transport envelope.

The proposed reservation lifetimes must be tested against slow upload connections. Extend them only through controlled, bounded renewal.

## 6.6 Storage reservation accounting

**Current WsprryPi controlled beta.** Use a dedicated Dropbox App Folder for uploads and monitor its local copy on the Mac. Do not query account space, request quota grants, or gate submissions on a free-space floor. Daily and cumulative pair counters are historical. Preserve individual issue limits, single-use invitations, guessing protections, and local resource checks. If Dropbox rejects a write, report the failure, retain the local export, and reconcile any partial pair before retrying.

**Future unrestricted public submissions.** If the maintainer decides to accept public submissions without a qualifying issue or a maintainer-issued PIN, complete [provider and Free-plan qualification](archive/qualification/upload-qualification.md) before enabling that access. This prerequisite is outside the current release scope. The [controlled WsprryPi exceptions](decisions/ADR-027.md) do not extend to unrestricted intake.

**Bounded public transport model only.** The following proposed allocations and ledger rules describe the offline design for unrestricted public intake. They do not establish reserved Dropbox capacity or authorize public intake.

| Allocation | Proposed ceiling |
|---|---:|
| WsprryPi | 200 MiB |
| QRSSMac | 250 MiB |
| Unallocated safety reserve | 50 MiB |
| **Total** | **500 MiB** |

The two ledgers may charge at most 450 MiB combined. Deduct the 50 MiB once when assigning project ceilings. Include ciphertext and exact receipt bytes in every reservation. Count each liability once as it moves between states. Use this calculation independently in each project ledger.

```text
Available project capacity
    = Assigned project ceiling
    - Pending committed objects
    - Active upload reservations
    - Uncertain transfer reservations
    - Quarantined remote objects
    - Abandoned session allowance
    - Any additional project-specific safety margin
```

Authorization must fail closed when capacity cannot be established.

Releasing a reservation requires confirmed expiration without residual liability, confirmed provider cleanup, or reconciliation establishing the correct outstanding storage charge.

Downloading a submission to the Mac does not independently authorize releasing remote storage capacity.

The mixed account also holds unrelated data. Earlier qualification runs modeled an account free-space floor and peer liabilities. Those readings are historical evidence only. Folder isolation protects access but cannot guarantee available storage.

Maintain one reviewed allocation schedule across deployments. For a transfer of capacity, stop new grants on the donor, reconcile outstanding liabilities, wait until they fit within the reduced allocation, enforce and verify its lower ceiling across all active versions, then raise the recipient ceiling. Prevent stale deployments or rollbacks from restoring old allowances. A new project starts with zero capacity. Preserve outstanding charges during account moves and cutovers.

Apply the same discipline to the aggregate daily and concurrency limits in Section 6.5. Assign project limits whose sums stay within eight admissions per UTC day and two concurrent submissions, with at most six daily per project. The exact split remains open. Do not reset consumed allowances during a cutover. Verify emergency shutdown across every deployment. Support Inbox must flag missing or stale project totals instead of counting them as zero.

## 6.7 Additional abuse controls

Implement:

- Per-project upload enablement.
- Global emergency intake disablement.
- Bounded per-origin or privacy-preserving rate limits.
- Challenge verification for anonymous reporting where appropriate.
- One-time authorization.
- Replay-resistant opaque capabilities with at least 256 bits of randomness.
- Separate capabilities for distinct operations.
- Strict project and destination binding.
- Server-generated filenames and paths.
- Existing issue-specific restrictions where applicable.
- Bounded authorization and completion payloads.
- No automatic notification before the required delivery checks pass.
- No unrestricted GitHub posting mechanism.

A public endpoint can still consume request capacity through rejected traffic. No architecture should promise immunity from Free-plan denial of service.

## 6.8 Mandatory fallback policy

Keep automated public uploads disabled if Free-plan qualification fails. Outside ADR-027, failure to enforce storage bounds also blocks unattended public uploads.

Permitted fallbacks include:

- Existing manual diagnostic transfer.
- Maintainer-issued invitations within the accepted scope of ADR-027 or separately approved for other projects.
- Manual local import into Support Inbox.

Do not silently activate unrestricted direct Dropbox uploads or paid infrastructure.

---

# 7. Cloudflare Free capacity model

Current published limits must be rechecked before deployment.

| Resource | Published Free allowance |
|---|---:|
| Worker requests | 100,000/day |
| Worker CPU | 10 ms per HTTP invocation |
| Worker memory | 128 MB |
| Worker subrequests | 50 per invocation |
| Durable Object requests | 100,000/day |
| Durable Object duration | 13,000 GB-seconds/day |
| SQLite rows read | 5 million/day |
| SQLite rows written | 100,000/day |
| SQLite storage | 5 GB total |

Workers Free supports SQLite-backed Durable Objects.

References:

- [Workers limits](https://developers.cloudflare.com/workers/platform/limits/)
- [Workers pricing](https://developers.cloudflare.com/workers/platform/pricing/)
- [Durable Objects pricing](https://developers.cloudflare.com/durable-objects/platform/pricing/)

## 7.1 Illustrative workload

Assume eight 25 MiB submissions across projects per day using 256 KiB transfer units. This is an aggregate traffic example. Evaluate admission separately against each partition, including receipts and prior backlog. A daily count allowance does not guarantee space.

| Activity | Daily operations |
|---|---:|
| Authorizations | 8 |
| Transfer requests | 800 |
| Submission completions | 8 |
| Base Worker requests | 816 |

This represents approximately 0.82% of the published Worker request allowance.

The calculation excludes retries, status checks, challenges, rejected traffic, maintenance, and other Workers sharing the same account.

Four Durable Object requests per transfer would produce approximately 3,200 requests before surrounding operations.

At ten actual SQLite row writes per transfer, transfer bookkeeping would consume approximately 8,000 row writes.

These are illustrative estimates. Actual usage must be measured, including indexes, updates, cleanup, duplicate requests, and the cost of failed operations.

## 7.2 Engineering acceptance thresholds

Preserve the existing qualification margins.

| Metric | Required result |
|---|---:|
| Maximum relevant Worker invocation CPU | <10 ms |
| p95 CPU | ≤7 ms |
| p99 CPU | ≤8 ms |
| Valid submission integrity mismatches | 0 |
| Accepted oversized objects | 0 |
| Accepted malformed submissions | 0 |
| Duplicate commits | 0 |
| Unbounded reservations | 0 |
| Unexpected infrastructure charges | $0 |

Apply CPU criteria separately to authorization, maximum-size transfer units, final transfer units, completion, reconciliation, and maintenance operations.

Cloudflare rounds invocation CPU and wall measurements down to whole milliseconds. Where available, obtain finer-grained measurements or use conservative interpretation around the acceptance thresholds.

Do not use average CPU, occasional platform tolerance, or successful HTTP responses as substitutes for qualification.

## 7.3 Deployment cost boundary

The architecture must remain functional without:

- Workers Paid.
- Workers Unbound billing upgrades.
- Paid queues.
- Paid log export.
- Paid object-storage expansion.
- A paid database.
- A third-party hosted processing service.

Validate each target account's effective plan, available telemetry, and remaining quotas independently before external qualification. Include APT and other distribution traffic wherever it consumes the same limits. The earlier personal-account snapshot does not qualify a project account. Never pool Free allowances across accounts.

---

# 8. Support Inbox application design

## 8.1 Recommended technology stack

| Area | Recommended technology |
|---|---|
| Language | Swift |
| UI | SwiftUI with AppKit integration |
| Menu bar | Native status item or MenuBarExtra |
| Platform | Apple silicon macOS |
| Project | Xcode application with local Swift packages |
| Concurrency | Swift structured concurrency and actors |
| Networking | URLSession |
| Authentication | OAuth authorization code flow with PKCE |
| Credentials | macOS Keychain |
| Hashing | CryptoKit |
| Local database | SQLite |
| Notifications | UserNotifications |
| Login launch | ServiceManagement |
| Logging | Unified logging with private data controls |
| Tests | Swift Testing and XCTest as appropriate |

Select and document the minimum macOS release during initial repository setup. It must support the selected APIs and the maintainer's intended deployment environment.

Avoid unnecessary third-party dependencies.

Evaluate maintained libraries for archive inspection, SQLite integration, and age encryption before selecting implementations.

Do not implement custom cryptographic primitives.

Apple provides native login-item support through [SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice/mainapp).

## 8.2 Application lifecycle

Support Inbox must:

- Launch normally from the Applications folder.
- Offer optional launch at login.
- Remain operational when its primary window closes.
- Provide a persistent menu bar item.
- Avoid unnecessary Dock presence during background operation.
- Prevent conflicting simultaneous instances.
- Restore pending work after restart.
- Reconcile after sleep and wake.
- Detect connectivity restoration.
- Remain responsive during large file operations.
- Shut down without corrupting state.
- Avoid requiring administrator privileges.

No public network listener is required.

The Mac reader has no OAuth callback. Only PIN operations use the issuer API.

## 8.3 Application modules

| Module | Responsibility |
|---|---|
| Application | Lifecycle and dependency assembly |
| Menu Bar | Status and primary commands |
| Inbox | Submission list and detail presentation |
| Intake Coordinator | Scheduling, state transitions, and recovery |
| Local folder | Event monitoring, discovery, and bounded reads |
| Security | Credentials, hashing, and decryption |
| Archive Inspection | Safe structural validation and extraction |
| Project Profiles | Project-specific contracts |
| Persistence | SQLite and filesystem coordination |
| Retention | Review, cleanup, and archival policies |
| Notifications | Local alerts |
| Diagnostics | Privacy-conscious internal logging |

Use explicit interfaces between modules so that all external services can be replaced by local deterministic test doubles.

---

# 9. User experience

The application should feel like a small native macOS utility with a conventional inbox window.

Use the Impeccable skill during UI implementation and review.

## 9.1 Menu bar

Proposed menu:

```text
Support Inbox
────────────────────────────────────
Monitoring                   Active
Last checked            2 minutes ago

WsprryPi
    2 ready for review
    1 awaiting verification

QRSSMac
    1 ready for review

1 submission needs attention
────────────────────────────────────
Open Support Inbox…
Check for Uploads Now
Import Submission…
Pause Monitoring
────────────────────────────────────
Settings…
View Activity…
Quit Support Inbox
```

The menu bar indicator should communicate:

- Idle.
- Processing.
- New submissions.
- Attention required.
- Authentication failure.
- Monitoring paused.
- Offline.

Use accessible symbols and text. Do not rely exclusively on color.

## 9.2 Main inbox window

Recommended layout:

```text
┌──────────────────────────────────────────────────────────┐
│ Support Inbox                                      ⚙     │
├───────────────┬──────────────────────────────────────────┤
│ All Projects  │ Search submissions…                     │
│               ├──────────────────────────────────────────┤
│ WsprryPi      │ Project   Case       Received   Status   │
│ QRSSMac       │ WsprryPi  492        Today      Reviewed │
│               │ QRSSMac   Anonymous  Today      Pending  │
│ ───────────   │ WsprryPi  490        Yesterday  Review   │
│ Needs Review  ├──────────────────────────────────────────┤
│ Pending       │ Submission details                       │
│ Reviewed      │                                          │
│ Quarantine    │ Receipt                     Valid        │
│ Resolved      │ Ciphertext SHA-256          Matched      │
│               │ Dropbox content hash        Matched      │
│               │ Decryption                  Pending      │
│               │ Archive inspection          Pending      │
│               │                                          │
│               │ [Inspect] [Reveal] [More…]               │
└───────────────┴──────────────────────────────────────────┘
```

Provide:

- Project filtering.
- Case and artifact searching.
- Status filtering.
- Sort by receipt or processing time.
- Individual verification results.
- Actionable failure explanations.
- Retry controls.
- Explicit decryption.
- Show selected, bounded plain text inside Support Inbox. Never reveal members in Finder.
- Local file links and an Archived view.

## 9.3 Settings

Organize settings into:

### General

- Launch at login.
- Background monitoring.
- Monitoring frequency.
- Notification preferences.
- Local storage location.
- Maximum concurrent processing jobs.

### Projects

- Project enablement.
- Local incoming folder and monitoring preference.
- Accepted artifact formats.
- Maximum artifact sizes.
- Encryption identity selection.
- GitHub repository association.
- Retention policies.

### PINs

On provisioned Macs, manage invitation records and create, check, or revoke a PIN.

### Security

- Private identity management.
- Automatic or manual decryption policy.
- Quarantine review.
- Local storage protections.
- Trusted intake configuration.

### Storage

- Local usage.
- Remote intake usage where available.
- Pending submissions.
- Quarantine usage.
- Retention review.
- Cleanup preview.

---

# 10. Submission lifecycle

Keep transport, verification, and operator disposition separate.

## 10.1 Primary flow

```text
Discovered
    │
    ▼
Awaiting counterpart
    │
    ▼
Ready to download
    │
    ▼
Downloading
    │
    ▼
Downloaded
    │
    ▼
Verifying transport
    │
    ▼
Transport checks passed
    │
    ▼
Awaiting decryption
    │
    ▼
Decrypting
    │
    ▼
Inspecting archive
    │
    ▼
Ready for review
    │
    ▼
Accepted
    │
    ▼
Resolved
    │
    ▼
Retention review
```

Alternative states include:

- Retry pending.
- Offline.
- Authorization required.
- Unsupported format.
- Unencrypted legacy ZIP.
- Quarantined.
- Rejected.
- Cleanup pending.
- Removed.

## 10.2 Verification semantics

| Status | Meaning |
|---|---|
| Received | Remote objects have been discovered |
| Downloaded | Local bytes are present |
| Transport checks passed | Required transport hashes and metadata agree |
| Decrypted | Authenticated decryption completed successfully |
| Inspected | Archive structure and applicable content checks passed |
| Ready for review | Automated acceptance prerequisites passed |
| Accepted | Maintainer explicitly accepted the submission |
| Quarantined | A security or integrity condition requires review |
| Unencrypted legacy ZIP | No external receipt or encryption |

Do not collapse these into a single generic success indicator.

A successful download must never imply successful verification.

A valid hash must never imply that a reporter is authenticated.

Authenticated decryption must never imply that the contained diagnostic archive is safe.

---

# 11. Receipt and transport contracts

## 11.1 WsprryPi

Preserve the existing version 1 receipt contract exactly.

Inspect the actual producing implementations and maintainer validator before implementing a Swift equivalent.

Support legitimate serialization from both:

- Browser-originated WsprryPi support bundles.
- Standalone SSH diagnostic clients.

Preserve handling of:

- Existing field names.
- Exact schema.
- Supported protocol version.
- Project identity.
- Case identity.
- Artifact identity.
- Key identity.
- Filenames.
- Size limits.
- Timestamp validation.
- Required and optional fields.
- Actual whitespace and formatting.
- Raw receipt bytes.

Do not require canonical JSON where the current contract permits multiple serializations.

Treat duplicate JSON keys, invalid types, malformed data, and unknown contract fields according to the existing strict validator.

Implement differential tests against the existing Python inspector and producer fixtures.

## 11.2 QRSSMac

Define a separate versioned transport contract for QRSSMac.

Preserve its existing internal `support-bundle-manifest.json`.

The recommended transport envelope includes:

| Field | Purpose |
|---|---|
| Schema identifier | Select QRSSMac receipt contract |
| Receipt version | Enforce supported transport version |
| Project | Identify QRSSMac |
| Case ID | Correlate support requests |
| Artifact ID | Uniquely identify the submission |
| Generated timestamp | Record creation time |
| Application version | Identify the producing release |
| Key ID | Select approved recipient |
| Archive format | Identify ZIP |
| Encrypted filename | Bind encrypted file |
| Encrypted size | Verify transferred length |
| Encrypted SHA-256 | Verify ciphertext |
| Archive size | Bound decrypted output |
| Archive SHA-256 | Verify original ZIP |

Define exact JSON field spellings, syntax, constraints, and supported serialization in a dedicated specification before implementation.

Use separate project-specific key identities.

## 11.3 Common trusted submission record

The upload coordinator must preserve an immutable or authenticated record of the accepted submission declaration.

Include:

- Project.
- Submission identifier.
- Artifact identifier.
- Expected encrypted size.
- Expected ciphertext SHA-256.
- Exact receipt SHA-256.
- Expected provider destination.
- Expected Dropbox content hash when applicable.
- Authorization time.
- Completion state.
- Provider file identity and revision when available.

Support Inbox must obtain this record through an authenticated channel or verify a signed record bound to the submission.

This prevents a later replacement of both the receipt and archive from silently appearing identical to the originally authorized submission.

The Worker must never receive the maintainer's decryption identity.

Keep transport authorization keys and age encryption identities independent.

---

# 12. Cryptographic integrity

## 12.1 Required checks

For every supported encrypted submission:

1. Retrieve the bounded receipt.
2. Hash the exact received receipt bytes.
3. Compare against the trusted submission declaration.
4. Parse and validate the applicable receipt contract.
5. Verify project, artifact, filename, and key binding.
6. Confirm provider object identity and revision.
7. Verify actual encrypted size.
8. Calculate the ordinary ciphertext SHA-256.
9. Calculate the Dropbox content hash independently.
10. Compare applicable declared and provider hashes.
11. Confirm successful authenticated age decryption when authorized.
12. Bound the decrypted output.
13. Calculate original archive SHA-256.
14. Compare the decrypted archive size and digest against the receipt.
15. Perform structural and project-specific archive validation.

A failure at any mandatory step prevents promotion.

## 12.2 Dropbox content hash

Implement the Dropbox content hash exactly as documented.

The algorithm uses 4 MiB blocks. Each block is SHA-256 hashed, the binary digests are concatenated, and that concatenated sequence is independently SHA-256 hashed.

Reference: [Dropbox content hash specification](https://www.dropbox.com/developers/reference/content-hash)

Compute ordinary SHA-256 and Dropbox content hash during a single bounded read where practical.

Test:

- Empty files.
- One-byte files.
- 4 MiB minus one byte.
- Exactly 4 MiB.
- 4 MiB plus one byte.
- Multiple complete blocks.
- Incomplete final blocks.
- Full configured artifact limits.

## 12.3 Age identity handling

Use a maintained implementation compatible with the existing WsprryPi age format.

Evaluate:

- A bundled, independently verified age executable.
- A maintained compatible native library.
- An isolated helper process with a well-defined interface.

Requirements:

- Never implement age cryptography independently.
- Never expose private keys in process arguments.
- Never place private keys in logs.
- Avoid unprotected temporary identity files.
- Use Keychain-protected secrets or securely referenced identity files.
- Support multiple approved keys during rotation.
- Bind each key to its approved project.
- Reject unexpected recipient identities.
- Preserve authenticated-decryption failure semantics.
- Enforce time and output limits.
- Keep decrypted output private until complete verification.

The first release should perform automatic ciphertext verification and require explicit maintainer authorization for decryption.

Automatic decryption may be introduced later through a separate security review.

---

# 13. Archive inspection

Treat all downloaded content as hostile until validation completes.

## 13.1 Common archive protections

Reject or safely handle:

- Absolute paths.
- Parent-directory traversal.
- Symbolic links.
- Hard links.
- Device nodes.
- Named pipes.
- Unsupported archive entry types.
- Duplicate paths.
- Case-insensitive collisions.
- Unicode normalization collisions.
- Malformed names.
- Excessive path depth.
- Excessive entry counts.
- Excessive compressed or uncompressed sizes.
- Excessive compression ratios.
- Unexpected nested archives.
- Truncated archive structures.
- Conflicting archive metadata.
- Attempts to overwrite existing files.

Never pass archive members to Finder, Quick Look, external viewers, or shell interpreters. Any future raw export requires separate design and approval.

Validate structural bounds during actual extraction, independently of header declarations.

Use an isolated staging directory with restrictive permissions and safe descriptor-relative filesystem operations.

## 13.2 WsprryPi profile

Implement compatible handling for:

- Age-encrypted TAR.GZ archives.
- Existing receipt version 1.
- Existing archive naming rules.
- Existing manifest structure.
- Required diagnostic paths.
- Existing bounded archive validation.
- Existing context and correlation requirements.
- Existing maintainer-inspection outcome classifications.

Use the production Python inspector as a behavioral reference.

Do not silently weaken any currently enforced validation.

## 13.3 QRSSMac profile

Support:

- Native QRSSMac diagnostic ZIP archives.
- Existing version 1 internal support manifest.
- Future age-encrypted ZIP submissions.
- Existing `ditto --keepParent` archive layout.
- Required `support-summary.txt`.
- Required `support-bundle-manifest.json`.
- Conditional diagnostic artifacts.
- Application-only bundles.
- Partial diagnostic collection.
- Optional screenshots.
- Optional crash reports.

Validate the actual produced ZIP structure, including any legitimate macOS metadata entries, before finalizing the archive allowlist.

### QRSSMac collection states

| Bundle mode | Processing outcome |
|---|---|
| `full` | Eligible for acceptance |
| `app_only` | Eligible with explanatory status |
| `partial` | Eligible with collection warning |
| Unknown | Unsupported or quarantine |

A failed Runtime diagnostic export may be the reason the reporter needs support. Preserve that evidence.

## 13.4 Legacy QRSSMac submissions

Permit explicit manual import of existing ordinary ZIP archives.

Perform:

- Local fingerprinting.
- Bounded archive inspection.
- Manifest validation.
- Diagnostic inventory.
- Duplicate detection.
- Safe presentation.

Clearly identify them as:

> Manual import · Unencrypted legacy ZIP

Never retroactively label these submissions cryptographically verified.

Automatic import from an untrusted public intake location must remain disabled for legacy unencrypted archives unless separately reviewed.

---

# 14. Dropbox integration

## 14.1 Recommended integration

The Mac uses [local folder monitoring](dropbox-integration.md). Dropbox desktop handles synchronization for the current WsprryPi deployment. Preserve the existing Cloudflare upload path.

## 14.2 Permission separation

The reporter receives a temporary submission capability. The coordinator retains its existing upload credentials. The Mac uses ordinary local file permissions, including explicit approval for Trash. The only API access is for PIN operations.

## 14.3 Application-specific Dropbox App Folders

Historical milestone 7.4.4 verified the WsprryPi App Folder and its empty `_Qualification/Incoming/` subtree. The production `Incoming/` directory subsequently received the verified WsprryPi pairs. The QRSSMac layout is provisional and provisioning is deferred. Confirm folder identity before use.

```text
/Apps/
├── Support Bundle Intake/
│   └── WsprryPi/
│       ├── Incoming/
│       └── _Qualification/Incoming/
└── QRSSMac Support/
    ├── Incoming/
    └── _Qualification/Incoming/
```

Follow the [destination contract](../Contracts/Common/declaration.md#dropbox-destination-binding). Each registration sees its own root. For the original producer contracts use `/Incoming/` for production and `/_Qualification/Incoming/` for synthetic qualification. The [WsprryPi direct Worker](invitations.md) stores paired files under a shared server-generated stem in the intake directory. The offline bounded coordinator uses a submission directory and appends `.receipt.json` to the encrypted filename. Verify compatibility and preserve original receipt bytes. Reporters never choose paths.

Limit normal discovery to the selected project’s intake directory. Use fresh credentials, stores, and cursors per account, registration, project, namespace, and environment. Preserve legacy material wherever the owner has moved it, including the previous WsprryPi sibling directory and the historical `/Support Bundle Intake/` and `/Project Support/` trees. Never migrate pending submissions or fall back to those roots. Preserve prior accounting records. Folder isolation does not partition the account quota.

## 14.4 Change discovery

Use macOS filesystem events to reconcile the selected local directory. Scan on launch, after changes, on monitored wake, and on demand. Preserve stable identities for unchanged pairs. Handle disappearance, replacement, incomplete pairs, and offline placeholders.

## 14.5 Local file consistency

Bind the directory to the project and local identity. Bound file reads, verify names and hashes, reject links, and recheck changes before inspection or file actions. Preserve archived evidence separately. Local discovery never proves remote delivery or usage.

---

# 15. Local storage and SQLite

## 15.1 Application storage

Proposed default location:

```text
~/Library/Application Support/Support Inbox/
├── Database/
│   └── support-inbox.sqlite
├── Incoming/
├── Staging/
├── Retained/
│   ├── WsprryPi/
│   └── QRSSMac/
├── Quarantine/
├── Resolved/
└── Diagnostics/
```

Use the appropriate application container location if macOS App Sandbox is selected.

Keep private diagnostic material out of the repository.

Do not place plaintext diagnostics in iCloud Drive, Dropbox synchronization folders, public temporary directories, or ordinary application logs by default.

Use restrictive file and directory permissions.

## 15.2 Database ownership

Use a single clearly defined persistence layer.

Recommended tables:

| Table | Purpose |
|---|---|
| `projects` | Project configuration and enablement |
| `submissions` | Durable submission identity and state |
| `remote_objects` | Dropbox object IDs, paths, and revisions |
| `artifacts` | Local artifact metadata |
| `receipts` | Receipt identity and validation outcome |
| `verification_results` | Individual verification checks |
| `processing_jobs` | Queued operations and retry state |
| `provider_cursors` | Discovery progress |
| `processing_events` | Privacy-conscious activity history |
| `retention_records` | Review and retention decisions |
| `cleanup_operations` | Durable cleanup requests and outcomes |
| `schema_migrations` | Database migration history |

Do not store OAuth refresh tokens, private encryption keys, reusable bearer credentials, or authorization secrets in SQLite.

## 15.3 Database requirements

- Explicit schema versioning.
- Transactional migrations.
- Foreign key enforcement.
- Uniqueness constraints.
- Idempotent processing.
- Durable retry state.
- Atomic cursor advancement.
- Explicit recovery of interrupted jobs.
- Safe concurrency.
- Bounded event history.
- Tested database backup and recovery.
- No plaintext diagnostic contents unless specifically justified.

Document the schema and its relationships in a maintained data-model document.

## 15.4 Crash recovery

For every filesystem and database operation, define behavior for interruption:

- Before download begins.
- During download.
- After download but before database update.
- During verification.
- During decryption.
- During archive inspection.
- Between filesystem promotion and state commit.
- During acknowledgment.
- During remote cleanup.

On startup, reconcile unfinished filesystem and database state.

Do not resolve uncertainty by deleting potentially valuable evidence.

---

# 16. Security and privacy requirements

## 16.1 Credential management

Use macOS Keychain for sensitive credentials.

Requirements:

- Dedicated application identity.
- Application-specific service identifiers.
- Minimum required access.
- Separate development and production credentials.
- Separate project encryption identities.
- No secrets committed to Git.
- No secrets embedded in application resources.
- No credentials in command-line arguments.
- No secret-bearing diagnostic dumps.
- Explicit credential revocation and replacement procedures.

## 16.2 Trust boundaries

Treat these as independent security boundaries:

1. Reporter device.
2. Reporter-generated archive.
3. Reporter-generated receipt.
4. Cloudflare authorization service.
5. Dropbox storage.
6. Support Inbox application.
7. Local private identities.
8. Maintainer-inspected plaintext.

Compromise of any one boundary must have a documented impact and recovery process.

## 16.3 Local privacy

Diagnostic submissions may contain:

- Callsigns.
- Frequencies.
- Hostnames.
- Hardware serial numbers.
- Local paths.
- IP addresses.
- Configuration data.
- Crash reports.
- Screenshots.
- Personal annotations.
- Log entries.

Use privacy-preserving application logs.

Notifications should avoid sensitive filenames, diagnostic contents, or private issue descriptions.

Disable automatic external telemetry and crash-report submission by default.

Document FileVault expectations, local backups, plaintext retention, and the limits of secure deletion on modern storage.

## 16.4 Resource isolation

Recommended initial local safeguards:

- One active archive extraction.
- Two concurrent downloads.
- Bounded hashing buffers.
- Configurable maximum local intake storage.
- Minimum free-disk reserve.
- Maximum decompressed archive size.
- Maximum archive entry count.
- Maximum individual entry size.
- Maximum extraction time.
- Maximum decryption time.
- Maximum outstanding processing jobs.

Establish exact archive-specific limits from existing contracts and representative synthetic fixtures.

Consider an isolated, restricted helper process for archive parsing and extraction.

## 16.5 Security review requirements

Before production use, perform adversarial review of:

- File parsing.
- Archive extraction.
- Credential handling.
- Key selection.
- Receipt correlation.
- Authorization replay.
- Provider object replacement.
- Resource exhaustion.
- Local filesystem race conditions.
- SQLite state recovery.
- Remote storage accounting.
- Notification information leakage.
- Cleanup behavior.
- Cross-project confusion.

---

# 17. Retention and cleanup

The initial implementation must preserve the maintainer's ability to review and recover received evidence.

## 17.1 Local archives

Use Inbox for current arrivals and Archived for retained copies. Archive saves both files, leaves the originals in place, and hides the row from Inbox across checks and restarts. Restore to Inbox returns the matching current row without discarding its private copy. Preserve legacy history internally. Allow Mark as Resolved and Reopen on inspected submissions in either mailbox. Keep Pending and Quarantine automatic. Do not display a separate Maintenance window, storage counters, or review deadlines. Never delete automatically.

Copy Link copies the original encrypted file’s absolute `file://` URL. A link is independent of Support Inbox and stops working when that path disappears. Preserve inbound compatibility for exact historical application links.

## 17.2 Local file actions

Under [ADR-015](decisions/ADR-015.md), select the original synced Incoming directory once per reader. Show in Finder and Delete require an accessible, matching local pair. Delete requires both files to be removable. Neither action uses a provider grant or depends on a case decision.

## 17.3 Cleanup interface

Disable unavailable actions. Confirm both filenames and the sync consequence, then move the pair to macOS Trash. Preserve existing archives. Report partial moves and never claim remote success. Automatic deletion and direct provider deletion are disabled.

---

# 18. Repository initialization

The repository already exists at:

[https://github.com/lbussy/Support-Inbox](https://github.com/lbussy/Support-Inbox)

The repository is reported to be empty.

The first implementation session must verify the actual state before creating files.

## 18.1 Proposed local checkout

```text
Support-Inbox
```

Use this as an independent repository.

Do not place it within WsprryPi, QRSSMac, or an existing experimental worktree.

Do not initialize a second repository inside another checkout.

Verify remote configuration and default branch before proceeding.

## 18.2 Proposed repository structure

```text
Support-Inbox/
├── AGENTS.md
├── README.md
├── ROADMAP.md
├── SECURITY.md
├── CONTRIBUTING.md
├── CHANGELOG.md
├── .gitignore
├── .gitattributes
├── .editorconfig
│
├── App/
│   ├── Support Inbox.xcodeproj/
│   ├── Sources/
│   │   ├── Application/
│   │   ├── MenuBar/
│   │   ├── Inbox/
│   │   ├── Settings/
│   │   ├── Notifications/
│   │   └── Resources/
│   └── Tests/
│
├── Packages/
│   ├── IntakeCore/
│   ├── IntakePersistence/
│   ├── DropboxIntegration/
│   ├── IntakeSecurity/
│   ├── ArchiveInspection/
│   ├── WsprryPiSupport/
│   └── QRSSMacSupport/
│
├── Services/
│   └── Cloudflare/
│       ├── README.md
│       ├── src/
│       ├── tests/
│       └── fixtures/
│
├── Contracts/
│   ├── README.md
│   ├── Common/
│   ├── WsprryPi/
│   └── QRSSMac/
│
├── Tests/
│   ├── Integration/
│   ├── Security/
│   ├── Recovery/
│   ├── Performance/
│   ├── Compatibility/
│   └── Fixtures/
│
├── Scripts/
│   ├── README.md
│   ├── Development/
│   ├── Validation/
│   └── Release/
│
├── docs/
│   ├── README.md
│   ├── implementation-plan.md
│   ├── architecture.md
│   ├── threat-model.md
│   ├── data-model.md
│   ├── submission-lifecycle.md
│   ├── transport-contract.md
│   ├── storage-abuse-prevention.md
│   ├── cloudflare-free-budget.md
│   ├── dropbox-integration.md
│   ├── cryptographic-validation.md
│   ├── archive-inspection.md
│   ├── retention-and-recovery.md
│   ├── existing-project-integration.md
│   ├── development.md
│   ├── testing.md
│   ├── release.md
│   ├── configuration.md
│   ├── operator-guide.md
│   ├── decisions/
│   └── development/
│
└── .github/
    ├── ISSUE_TEMPLATE/
    ├── pull_request_template.md
    └── workflows/
```

Internal identifiers must follow Swift, Xcode, and platform syntax requirements. User-facing product names must consistently use **Support Inbox**.

Start with documentation and the necessary tracked directories. Create application projects, packages, and workflow files when their corresponding implementation phases begin.

Avoid filling the repository with empty placeholder implementations.

## 18.3 Initial files to create

The initial repository setup should create the following useful files before application development.

| File | Required initial content |
|---|---|
| `README.md` | Product purpose, intended architecture, supported projects, current status |
| `AGENTS.md` | Repository instructions and authorization boundaries |
| `ROADMAP.md` | Implementation phases and acceptance status |
| `SECURITY.md` | Vulnerability handling and disclosure guidance |
| `CONTRIBUTING.md` | Development conventions and validation expectations |
| `CHANGELOG.md` | Unreleased section without fabricated releases |
| `.gitignore` | Build products, credentials, private diagnostic material |
| `.gitattributes` | Text normalization and appropriate binary handling |
| `.editorconfig` | UTF-8, indentation, and line-ending conventions |
| `docs/README.md` | Documentation index |
| `docs/implementation-plan.md` | Complete approved implementation plan |
| `docs/architecture.md` | Proposed component boundaries and trust model |
| `docs/threat-model.md` | Threats, assumptions, and mitigations |
| `docs/existing-project-integration.md` | Existing WsprryPi and QRSSMac contracts |
| `docs/cloudflare-free-budget.md` | Benchmarks, limits, qualification requirements |
| `docs/storage-abuse-prevention.md` | Required storage protections and unresolved transport decisions |
| `docs/testing.md` | Test strategy and execution boundaries |
| `Contracts/README.md` | Contract ownership and versioning |
| `Tests/Fixtures/README.md` | Synthetic fixture rules |
| `Services/Cloudflare/README.md` | Proposed service boundaries and deployment prohibition |

Do not select or publish a software license without the repository owner's decision.

Do not invent signing identities, production domain names, Dropbox application identifiers, or credential values.

## 18.4 Proposed initial README

Historical example. The links in this code block are relative to the repository root. See the [current README](../README.md) for the maintained entry points.

```markdown
# Support Inbox

Support Inbox is a native macOS menu bar application for receiving, validating, and managing encrypted diagnostic support submissions.

The initial supported projects are WsprryPi and QRSSMac.

## Purpose

Support Inbox provides a maintainer-controlled environment for independent cryptographic verification, authenticated decryption, safe archive inspection, submission tracking, and retention management.

The proposed architecture uses Dropbox for temporary storage and Cloudflare Workers Free for bounded upload coordination and abuse prevention.

## Current status

Planning and repository initialization.

No production intake service or application release is available from this repository.

## Design objectives

- Preserve anonymous support reporting.
- Keep private decryption identities under maintainer control.
- Verify submission integrity independently.
- Bound remote and local storage consumption.
- Support offline recovery.
- Maintain compatibility with existing WsprryPi diagnostic contracts.
- Support QRSSMac diagnostic ZIP archives.
- Avoid mandatory recurring infrastructure expenses.

## Documentation

- [Implementation plan](docs/implementation-plan.md)
- [Architecture](docs/architecture.md)
- [Threat model](docs/threat-model.md)
- [Roadmap](ROADMAP.md)
- [Documentation index](docs/README.md)
- [Security](SECURITY.md)
```

## 18.5 Proposed initial `.gitignore`

```gitignore
# macOS
.DS_Store
.AppleDouble

# Xcode
DerivedData/
xcuserdata/
*.xcuserstate
*.xcarchive
*.xcresult

# Swift
.build/
.swiftpm/xcode/

# Local build and distribution
build/
dist/
*.dmg
*.pkg

# JavaScript and Cloudflare
node_modules/
.wrangler/
.dev.vars
.dev.vars.*
.env
.env.*
!.env.example

# Local credentials and signing material
*.p12
*.pfx
*.pem
*.key
*.mobileprovision
*.provisionprofile
*.agekey
*.age-identity.txt

# Private application data
*.sqlite
*.sqlite-shm
*.sqlite-wal
*.sqlite3
*.db

# Private diagnostic material
Private/
LocalData/
Incoming/
Staging/
Retained/
Quarantine/
Resolved/
*.receipt.json
*.age
*.zip
*.tar.gz

# Local logs and evidence
*.log
PrivateEvidence/
LocalRuns/

# Local AI and design tooling
.agents/
.claude/
.codex/
.impeccable/
chatgpt-context/
```

Prefer generated synthetic fixtures. If specific binary fixtures must be tracked, add narrowly scoped exceptions only after a privacy and provenance review.

Commit dependency lockfiles required for reproducible builds.

## 18.6 Initial `AGENTS.md` requirements

The repository instructions must establish:

- Inspect repository status before editing.
- Preserve existing work.
- Do not stage, commit, push, publish, or deploy without explicit authorization.
- Keep work within the selected implementation phase.
- Treat adjacent repositories as read-only unless separately authorized.
- Preserve existing WsprryPi qualification evidence.
- Require Impeccable for UI implementation.
- Use external build and DerivedData directories.
- Keep live diagnostic data outside the repository.
- Never retrieve credentials without authorization.
- Never use production Dropbox storage during routine tests.
- Never perform external benchmarks without explicit authorization.
- Never enable paid Cloudflare products without explicit authorization.
- Never weaken validation merely to satisfy performance thresholds.
- Never automatically delete remote submissions during development.
- Require project-specific compatibility tests.
- Require adversarial assessment before phase completion.
- Require documentation impact reporting.
- Keep prose paragraphs on one physical Markdown source line.
- Use the Oxford comma.
- Distinguish proposed, implemented, verified, and unresolved behavior.
- Report failed, skipped, and unperformed validation honestly.
- Keep user-facing naming consistent with **Support Inbox**.

Add explicit instructions that a plan, roadmap, or future-phase document does not independently authorize execution of that phase.

---

# 19. Implementation phases

The personal installation covers WsprryPi. Keep the legacy compatibility checks. QRSSMac online integration is deferred until separately selected. Earlier records use the original milestone numbers.

Each phase must produce a coherent, independently testable result.

Do not silently advance into a later phase or externally authorized activity.

## Phase 1 — Repository initialization and source reconciliation

- **Objective:** Establish the independent project and its engineering authority.

### Tasks

- Verify the empty remote repository.
- Establish the local checkout.
- Create the initial repository structure.
- Create starting documentation and repository configuration.
- Preserve this complete implementation plan.
- Inspect the actual WsprryPi and QRSSMac source references.
- Record reviewed revisions and relevant uncommitted source identities.
- Identify contract differences.
- Record existing benchmark evidence without private data.
- Establish the initial architecture decision register.
- Identify outstanding owner decisions.

### Acceptance

- Independent repository exists locally.
- Initial files are complete and internally consistent.
- All documentation links resolve.
- No application implementation has begun.
- No external services have been configured.
- Neither existing product repository has been modified.
- No commit or push without explicit authorization.

---

## Phase 2 — Contracts, threat model, and synthetic test infrastructure

- **Objective:** Establish the behavioral requirements before application development.

### Tasks

- Document WsprryPi receipt version 1.
- Document existing QRSSMac manifest version 1.
- Define the proposed QRSSMac transport receipt.
- Define common trusted submission identity.
- Define error and verification classifications.
- Define the submission lifecycle.
- Define remote storage accounting.
- Establish archive safety requirements.
- Establish cryptographic trust boundaries.
- Create synthetic diagnostic fixture generators.
- Establish isolated local mock services.
- Define differential testing against existing validators.

### Acceptance

- Valid existing WsprryPi receipt serializations are represented.
- Legitimate QRSSMac collection modes are represented.
- Malformed and malicious test cases are specified.
- No real diagnostic data is required.
- Network access fails closed in the local harness.
- Unresolved contract decisions are explicitly identified.

---

## Phase 3 — Native macOS application foundation

- **Objective:** Build the standalone application shell.

### Tasks

- Create the Xcode application.
- Establish local Swift packages.
- Implement menu bar lifecycle.
- Implement primary window management.
- Implement settings navigation.
- Implement application logging.
- Implement optional login launch.
- Implement single-instance protection.
- Implement dependency injection.
- Establish mock submission data.
- Review light mode, dark mode, accessibility, and display scaling.

### Acceptance

- Application launches and terminates cleanly.
- Closing the main window preserves intended monitoring behavior.
- Menu bar commands work.
- No real network services are required.
- UI remains responsive under simulated processing.
- Impeccable review is completed.

---

## Phase 4 — Local persistence and processing coordinator

- **Objective:** Establish durable, recoverable submission processing.

### Tasks

- Implement SQLite schema.
- Implement migrations.
- Implement project profiles.
- Implement submission identities.
- Implement processing jobs.
- Implement transactional state transitions.
- Implement retry handling.
- Implement restricted local directories.
- Implement crash recovery.
- Implement activity history.
- Implement local resource accounting.

### Acceptance

- Interrupted operations recover correctly.
- Duplicate imports remain idempotent.
- Invalid transitions are rejected.
- Database migrations are tested.
- Successful checks never relax containment or confer trust. Retention records a workflow decision only.
- Local storage exhaustion fails safely.

---

## Phase 5 — Cryptographic verification

- **Objective:** Restore independent end-to-end integrity verification locally.

### Tasks

- Implement bounded file hashing.
- Implement ordinary SHA-256.
- Implement Dropbox content hash.
- Implement receipt hashing.
- Implement strict receipt validation.
- Implement secure credential access.
- Implement project-specific key selection.
- Integrate a maintained age implementation.
- Implement bounded authenticated decryption.
- Verify original archive hashes.
- Implement negative cryptographic test cases.

### Acceptance

- Known-answer hash tests pass.
- Existing valid WsprryPi fixtures pass.
- Altered ciphertext is rejected.
- Altered receipt bytes are detected when bound to a trusted declaration.
- Incorrect identities are rejected.
- Truncated ciphertext is rejected.
- Decrypted plaintext is never promoted on authentication failure.
- No private credentials appear in logs.

---

## Phase 6 — Archive inspection and project profiles

- **Objective:** Safely understand both diagnostic formats.

### Tasks

- Implement common archive safeguards.
- Implement TAR.GZ inspection.
- Implement ZIP inspection.
- Implement WsprryPi manifest validation.
- Implement QRSSMac manifest validation.
- Implement collection-quality reporting.
- Implement legacy ZIP import.
- Implement isolated extraction.
- Implement quarantine.
- Implement manual inspection workflow.

### Acceptance

- Existing legitimate WsprryPi archives pass.
- Existing legitimate QRSSMac ZIP layouts pass.
- Application-only and partial QRSSMac bundles are classified correctly.
- Malicious archive fixtures are rejected safely.
- No archive member escapes the staging directory.
- No archive contents are executed.
- All inspected submissions retain the warning. Legacy ZIPs retain their format label.

**At this point, Support Inbox provides a useful offline maintainer application without Cloudflare or Dropbox integration.**

---

## Phase 7 — Dropbox discovery and read-only intake

- **Objective:** Automate submission discovery and download.

### Tasks

- Implement the Dropbox client.
- Implement OAuth with PKCE.
- Implement Keychain credential storage.
- Implement bounded initial enumeration.
- Implement change cursors.
- Implement object reconciliation.
- Implement revision-bound downloads.
- Implement offline recovery.
- Implement unmatched-pair handling.
- Implement user-visible synchronization status.

Develop against deterministic mocks first.

### Acceptance

- Mock account discovery works.
- Cursor advancement survives crashes.
- Expired cursors recover correctly.
- Repeated events do not cause duplicate acceptance.
- Changed revisions invalidate stale verification.
- Interrupted downloads recover safely.
- No write or delete authority is required for normal intake.

Live Dropbox validation requires separate authorization.

---

<a id="phase-7--cloudflare-upload-coordination-and-storage-qualification"></a>

## Phase 8 — Cloudflare upload coordination and storage qualification

- **Objective:** Establish whether a bounded public intake mechanism can operate sustainably within Free-plan limits.

### Tasks

- Review existing WsprryPi experimental implementation.
- Align the Worker, Mac, and synthetic fixtures with ADR-022 locally under Gate B. Require cross-project rejection at identical relative paths. Follow the [revised Gate D sequence](archive/qualification/phase-7-authorization.md#phase-744-app-folder-transition) before live qualification.
- Preserve the evidence from the original issuer. Its URLs were retired in historical milestone 8.1.9. Keep them disabled.
- Evaluate bounded upload-session variants.
- Implement local authorization and quota simulations.
- Implement durable offset accounting.
- Implement replay and concurrency protection.
- For the bounded public transport only, implement static project reservations and enforce the aggregate limits in Section 6.6 across independent deployments.
- Adapt the historical milestone 7.3 single-authority rehearsal to independent project ledgers. Verify the [destination contract](../Contracts/Common/declaration.md#dropbox-destination-binding) in the Worker, Mac, and fixtures together. Rerun compatibility and offline recovery tests before live testing.
- For historical milestone 7.6, restore the original issue-specific WsprryPi temporary upload links for controlled beta use only. The Worker limits link issuance. It cannot enforce uploaded byte counts before storage. Unrestricted public intake remains disabled. The previous session pilot stopped before transfer and its authorization does not carry over. See [historical milestone 7.6](archive/qualification/phase-7-6.md).
- [historical milestone 7.6 live result](archive/qualification/phase-7-6.md#live-execution) · On 16 December 2026 UTC, the protected WsprryPi direct issuer on Cloudflare Free passed the 64 KiB canary and 25 MiB transfer across separate attempts. Independent readback matched both encrypted bundles and both receipts byte for byte, including SHA-256 and Dropbox content hashes. Intermittent pre-issuance 403 responses required bounded retries. Their cause remains unresolved.
- After the historical milestone 7.6 pilot, the direct Worker was disabled, temporary credentials were revoked, and secret bindings were removed. [historical milestone 7.8](archive/qualification/phase-7-authorization.md#phase-78-cleanup) removed the temporary Gate E deployment and four synthetic Dropbox files under Gate I on 16 December 2026 UTC. The live result establishes functional transport only. CPU thresholds and sustained Free viability remain unverified. The [subsequent controlled beta cutover](archive/qualification/phase-8-1.md#activation-result) left unrestricted public intake and paid services off.
- For separately authorized provider campaigns, reconcile the authorization plan with per-account deployments, credentials, isolation, and resource limits. Partition the proposed outstanding storage caps across deployments before testing. The shares must sum to at most 80 MiB during F1. The owner cancelled WsprryPi extended screening (7.7). The 7.6 pilot and 7.8 cleanup are complete. The [7.9 review](decisions/ADR-020.md#phase-79-wsprrypi-decision) recorded a functional pass and an owner-approved exception for WsprryPi controlled beta development only. Preserve outstanding liabilities and report any unverified performance targets. Charge each test reservation against both its test share and its project ceiling. Divide the separate traffic and operation budgets across deployments as well. Measure CPU and Free-plan compliance independently for each target account. Recheck each target account under Gate C before Gate E.
- Implement uncertain-provider-operation recovery.
- Implement authenticated completion records.
- Establish local capacity estimates.
- Perform controlled external qualification only after authorization.

### Acceptance

- Actual transfer limits are enforced.
- Oversized objects cannot be committed.
- Replays cannot duplicate storage.
- For unrestricted public intake, storage reservations remain bounded when both projects admit work concurrently, the Mac is offline, one partition fills, unrelated Dropbox usage grows, or a deployment rolls back.
- Confirm App Folder isolation for each project under qualification. Require simultaneous, distinct, least-privilege grants within the same project namespace and rejection of foreign bindings even at identical relative paths. Verify shared object visibility only with approved synthetic traffic.
- Tests demonstrate that receipt bytes count toward partition exhaustion, stale free-space readings block grants, cross-project requests fail, reallocation preserves liabilities, aggregate reports flag stale data, and normal discovery excludes qualification paths.
- Anonymous eligibility and abuse controls remain operational.
- CPU thresholds are satisfied.
- Actual provider behavior is qualified.
- No paid capacity is required.
- Failed tests do not trigger automatic fallback to unrestricted direct upload.

Apply [ADR-020](decisions/ADR-020.md) and the [authorization plan](archive/qualification/phase-7-authorization.md) per project. Qualify WsprryPi first through cleanup and the 7.9 evidence review. Require its own provider and CPU results, local multi-project isolation tests, and combined operating evidence for unrestricted public intake. The approved 7.9 exception satisfies the evidence prerequisite for controlled beta development only. Full storage and CPU requirements still apply to public intake. Use the two-case result for the WsprryPi decision. Report statistical targets that the sample cannot establish as unverified. Do not schedule extended screening.

Defer QRSSMac provisioning and external work until after the first release. Repeat the gates independently and demonstrate combined operation before closing Phase 8 overall. Preserve both projects in the production definition of done.

---

## Phase 9 — WsprryPi producer integration

- **Objective:** Connect the existing WsprryPi reporting workflow to Support Inbox.

The [Phase 9 producer integration](archive/qualification/phase-8.md) was completed under Gate G. Further WsprryPi changes require separate authorization. The beta-only rollout permits a breaking transport change. Follow the [cutover checklist](decisions/ADR-020.md#beta-transition) for signed browser configuration, regenerated SSH packages and pinned commands, tester communication, and recovery. Preserve received submissions. Separate approvals covered Gate J activation and retirement of the personal issuer URLs.

### Tasks

- Reconcile the current browser and SSH production paths.
- Preserve existing receipt version 1.
- Preserve local diagnostic collection and download.
- Integrate direct Dropbox links for controlled beta development under the [historical milestone 7.9 exception](decisions/ADR-020.md#phase-79-wsprrypi-decision). Preserve manual review.
- Preserve anonymous reporting.
- Preserve issue-specific reporting.
- Maintain signed configuration and authorization boundaries.
- Provide truthful submission status.
- Update operator documentation.
- Execute existing regression and new integration tests.

### Acceptance

- Both browser and SSH workflows produce compatible submissions.
- Existing valid receipts remain accepted.
- Local export remains available during service outages.
- No client receives Dropbox credentials.
- Only an explicit maintainer decision can mark a submission accepted for support. All content remains untrusted.
- Existing production protections remain intact.

---

## Phase 10 — WsprryPi controlled beta activation

The [first attempt](archive/qualification/phase-8-1.md#operational-results) verified the original browser and standalone SSH deliveries. Activation stopped during manual fallback. The [repair merged into devel](https://github.com/WsprryPi/WsprryPi/commit/322a631a0bcfaca9a832651fe9d43bdc36c1dc24). Retain [ADR-024](decisions/ADR-024.md) recovery controls. Adopt [ADR-025](decisions/ADR-025.md) for the remaining work before QRSSMac.

1. **8.1.1–5 · Preserve completed evidence.** Reuse verified grants, stored pairs, Mac checks, issuer, and existing storage protections. Monitoring resumed under the later Gate J approval.
2. **8.1.6 · Gate G complete.** The [Gate G producer and package](archive/qualification/phase-8-1.md#gate-g-result) were used for live verification. Any rollout must include the [merged browser consent repair](archive/qualification/phase-8-1.md#browser-consent-repair). Keep the LAN UI on HTTP. Send through the Pi using the same transfer module as the standalone SSH package. Preserve consent, exact reviewed bytes, anonymous handoff, and local export. Require HTTPS for external traffic. No tester certificates or station origin enrollment.
3. **8.1.7 · Operational verification.** [Both synthetic deliveries passed](archive/qualification/phase-8-1.md#gate-j-verification-attempt). The anonymous manual redirect succeeded without an upload. The [browser consent repair](archive/qualification/phase-8-1.md#browser-consent-repair) passed review. Preserve counters, retained pairs, and legacy recovery state.
4. **8.1.8 · Controlled beta.** [Gate J activated with zero issue allowances and no invitations](archive/qualification/phase-8-1.md#activation-result). Follow [ADR-026](decisions/ADR-026.md) for one-use six-digit invitations without GitHub, a signed policy without a File Request URL, and a signed `minimum_client_protocol` of 2 for the new beta. Use [24-hour one-use PINs and a long-lived signed policy](invitations.md#long-lived-policy) ending `2099-12-31T23:59:59Z`. No routine policy renewal or signing key rotation is planned. Keep guessing limits and Dropbox upload links independent. The [integrated producer and standalone package](invitations.md#final-gate-g-evidence) passed local reconciliation. The [activation record](archive/qualification/phase-8-1.md#activation-result) covers hosted verification and staged recovery. Tester access requires a later decision. Preserve application and APT versions, SemVer checks, and receipt v1. Generation 7 originally used `minimum_upload_version` of `4.0.0-rc.2.2-devel` without the temporary qualification override. The [Worker and reader](invitations.md) passed offline interoperability and recovery checks. Activation verified denial and read-only monitoring. The subsequent generation 9 invitation test passed. Issue access remains closed after controlled verification. Preserve the direct-link risk boundary and disabled public intake.
5. **8.1.9 · Retirement.** [Legacy production and preview URLs retired](archive/qualification/phase-8-1.md#legacy-issuer-retirement) on 17 December 2026. Both legacy paths returned 404. Replacement packages and signed generation 7 verified. Preserve the disabled Worker and evidence.

[Post-activation verification](archive/qualification/phase-8-1.md#live-invitation-verification) passed with rc.2.3, generation 9, and one synthetic invitation delivery. The [RC.2.4 issue test](archive/qualification/phase-8-1.md#option-b-verification) also passed.

**Operator manual complete.** [WsprryPi-Docs PR #39](https://github.com/WsprryPi/WsprryPi-Docs/pull/39) merged into the documentation repository’s devel branch at [49ecaf2](https://github.com/WsprryPi/WsprryPi-Docs/commit/49ecaf2ab3024d7a8e8e8fac70b0f1f43ff4ad15). The support overview, Maintenance index, and Support Bundle guide cover private invitations, consent, SSH alternatives, and recovery. The manual describes issue-based delivery conditionally. Communicate current invitation access separately before tester rollout.

Acceptance requires the same issue association or absence of an issue, case, v1 receipt bytes, sizes, and hashes across each transfer, authenticated decryption by consent, successful archive inspection, no duplicate on restart, working local export and anonymous reporting, and a verified shutdown path. Keep unresolved pairs for manual review. Never classify a direct pair as independently declared. A failed check stops activation. No extended campaign, public enablement, or automatic deletion follows from this phase.

### Option B

**Complete.** The deployed Worker at `c57d2b7` passed [controlled live verification](archive/qualification/phase-8-1.md#option-b-verification) with WsprryPi `657852a1` and the standalone package rebuilt from the release tag. The [offline harness](../Services/Cloudflare/README.md) verified issue and invitation request bodies from WsprryPi `3490ae22` against the candidate Worker using synthetic storage and provider responses. Invalid declarations made zero provider calls and left the full issue allowance available. Earlier Pi clients send an empty POST, and the pre-Option B Worker rejects a nonempty body on an enabled issue. Since [Gate J](archive/qualification/phase-8-1-10-gate-j.md#activation-result), each valid open WsprryPi issue qualifies automatically once. Follow-ups and private contacts use one-time PINs. Invitations remain available.

**Selected follow-up.** [Phase 11](#phase-11--issue-and-pin-intake) replaces individual issue approvals after a separately authorized rollout. The preceding status describes the deployed beta.

Both the LAN console and standalone SSH path use the shared Pi uploader. After signed policy verification and consent, the Pi sends the following HTTPS request to the pinned issuer. Replace `{issue}` with the existing positive decimal issue number matching `[1-9][0-9]{0,9}`. No query string is allowed.

```http
POST /v1/issues/{issue}/uploads HTTP/1.1
Host: support.wsprrypi.net
Content-Type: application/json
Content-Length: 21

{"client_protocol":2}
```

The body is exactly the 21 UTF-8 bytes shown, without a BOM, whitespace, trailing newline, or compression. Require one `application/json` media type (case-insensitive, no parameters). Bound the actual body read and verify end of input independently of the declared length. Reject empty, truncated, oversized, malformed, or differently serialized bodies, including missing, duplicate, or extra fields, strings, booleans, nulls, decimals, protocol 1, and future versions. The declaration identifies compatibility only. It neither authenticates a reporter nor authorizes an issue. No application version is sent or required by this endpoint.

Preserve existing routing, mode, origin, and signed policy checks. For requests reaching protocol validation, return HTTP 400 on any declaration or media type failure before reserving an allowance or contacting Dropbox. A valid declaration proceeds to normal issue authorization. Return 403 for closed, unauthorized, or expired issues and 429 for exhausted allowances. Neither denial issues links. Preserve per-issue limits, expiry checks, and accounting after reservation.

Only HTTP 200 with the existing JSON object containing exactly `bundle` and `receipt` as distinct validated Dropbox upload links permits transfer. Treat HTTP 400 as incompatibility in either rollout direction. Advise updating the client or contacting the maintainer and retaining both files. Never retry with an empty body, downgrade, or switch delivery paths automatically. Preserve interrupted-transfer reconciliation, local export, invitation redemption, receipt schema 1, encryption, and archive formats.

Before opening access, use synthetic fixtures and isolated provider doubles to verify both Pi paths, both mixed-version failures on an enabled fixture, all rejection cases, unchanged allowances and zero provider calls on protocol rejection, successful authorized delivery, invitations, interruption recovery, and local export.

---

<a id="phase-8110--issue-and-pin-intake"></a>

## Phase 11 — Issue and PIN intake

[ADR-027](decisions/ADR-027.md) governs this phase. [Local implementation and adversarial results](archive/qualification/phase-8-1-10.md) cover Gate B only. [R19 Gates C, E, and F closed](archive/qualification/phase-8-1-10-qualification-r19.md#accepted-closeout) with an owner-approved exception for the final 403. All three authorization workflows passed with simulated links. [Actual synthetic delivery](archive/qualification/phase-8-1-10-delivery.md) passed Gates B, C, D and F. All three pairs verified through the local issuer. [Readiness assessment 1](archive/qualification/phase-8-1-10-readiness.md#result) closed. The owner accepted [two controlled exceptions](decisions/ADR-027.md#controlled-activation-exceptions). [Gate J activated](archive/qualification/phase-8-1-10-gate-j.md#activation-result) on 21 December 2026. Both production paths passed delivery and decryption. Keep the deployed issue map closed. Use the existing Worker, direct-beta Durable Object, Dropbox transport, and Mac reader. Freeze both WsprryPi RC.2.4 clients, signed policy validation, consent, Option B and invitation wire formats, destinations, encryption, archive, and receipt schema 1.

1. **Issue admission.** Validate the existing protocol 2 request before any external lookup. Query only the fixed WsprryPi/WsprryPi repository using the canonical positive issue number. Require the matching number, repository, stable issue identity, open state, and absence of a pull request marker. Locked open issues qualify. Reject redirects, mismatches, and malformed results. Distinguish invalid or closed issues from temporary lookup failure, rate limiting, and timeout using existing denial and unavailable responses. Never authorize from stale results. Leave the allowance untouched on lookup failure. PIN redemption remains independent of GitHub.
2. **One durable charge.** In one SQLite transaction, recheck enablement, generation, deadline, and unspent status, charge the issue, and persist its server-generated stem and expected pair before requesting links. Use the existing issue counter and retain stable identity to detect renumbering or transfers. Treat every prior positive production count as spent, including beta tests. Preserve historical counts above one. Resolve ambiguous migration records before activation. Never fall back to the legacy issue map for extra grants. Preserve the charge across restarts, policy changes, closure, reopening, and rollback.
3. **Invitations.** Replace the single-active-row check with independent maintainer invitations. Preserve private creation, one-time display, 24-hour lifetime within policy expiry, keyed verifiers, collision and reuse protections, shared rolling guess limits, authenticated status, and individual revocation. Consume once and bind the stem, case, and artifact atomically. Keep PIN issue association entirely local. A PIN neither spends nor restores the direct issue allowance. Check shutdown before link creation and before returning links on both paths.
4. **Mac records.** Persist an optional private concern with a local ID, name or callsign, contact details, notes, and optional issue reference. Support multiple invitations per concern, late linking, correction, and restart. Store opaque invitation IDs before sending creation requests so lost replies can be checked. Keep PINs and links out of durable records. Show original and follow-up deliveries together while distinguishing local annotations from receipt evidence. Allow tracking an issue created separately without posting to GitHub.
5. **Reporting and recovery.** Show grants, observed retained bytes, missing or rejected objects, last successful observation, and incomplete coverage. Include oversized and unmatched objects even when inspection refuses them. Deduplicate by object and revision, account for replacement and confirmed removal, and never infer zero usage from a failed scan. Warn on anomalies without requiring fresh monitoring for admission. Preserve local exports, manual inspection, and read-only investigation during shutdown. Never automatically delete remote files.

### Acceptance and adversarial assessment

The table defines the offline checks. See the Gate B record above for evidence and remaining operational limits.

| Risk | Required result |
|---|---|
| Two clients race, or a used issue reopens | Exactly one grant across both clients. Replay after restart, generation change, migration, or rollback yields none. |
| Closed issue, pull request, wrong repository, redirect, or GitHub outage | No Dropbox operation or charge. Test locked open issues, stale responses, and an available PIN path during outage. |
| Issue closes between lookup and commit | Define eligibility at the fresh GitHub observation. Bound lookup age and discard delayed results. GitHub and SQLite cannot commit atomically. |
| One link succeeds, the response is lost, or a write is interrupted | Keep the charge, inspect both expected paths, preserve local files, and use a new PIN only after review. No automatic retry or allowance reset. |
| Multiple active PINs increase guessing exposure | Test collision, leading zeroes, expiry, aggregate lockout, concurrent redemption, and independent revocation. Qualify a finite concurrency limit before activation. |
| Wrong local association or forged evidence | Validate the authenticated consumed record, stem, case, artifact, and null issue URL for PIN pairs. Check issue stem and receipt URL for direct pairs. Quarantine mismatches for review. Never merge by reporter or arrival time. |
| Oversized receipt, repeated revision, rejected listing, or stale Mac | Report observed bytes or explicitly incomplete coverage. Preserve local size checks. Monitoring failure alone does not close admission. |
| Shutdown races provider calls | Withhold new links, preserve uncertain charges, and reconcile already issued capabilities. Confirm a safe return to PIN-only operation. |

Run both unchanged LAN and SSH fixtures through both paths with synthetic GitHub and Dropbox providers. Verify exact request and response compatibility, decryption, byte comparisons, privacy, and late correlation after restart. Repeat assessment after repairs. Subject to the two documented controlled exceptions, before requesting Gate J separately qualify Free-plan costs, lookup limits, migration, operational recovery, and shutdown under the accepted storage exposure in ADR-027 under the applicable Section 21 gates. No live authority follows from this plan.

## Phase 12 — Live Mac inbox

Completed. Verify the [live inbox workflow](development.md#use-the-wsprrypi-inbox) with the existing reader, keeping simulated cases separate.

## Phase 13 — New packet alerts

Completed. Preserve [one alert per check](development.md#new-packet-alerts) when new packets are ready for inspection.

## Phase 14 — Permanent archive containment

Completed. Enforce [ADR-028](decisions/ADR-028.md) during inspection, retention, and recovery. Keep diagnostic content untrusted throughout its lifetime.

## Phase 15 — Retention, cleanup, and maintenance

- **Objective:** Provide safe lifecycle management and remote storage recovery.

### Tasks

- Preserve explicitly archived submissions and prior history.
- Implement cleanup preview.
- Confirm local moves to Trash.
- Implement local archive disposition.
- Keep internal storage checks independent of the inbox interface.
- Implement ambiguous deletion recovery.
- Provide Inbox and Archived views without retention reminders.
- Implement privacy-conscious support diagnostics.

### Acceptance

- No automatic loss of unresolved evidence.
- Cleanup targets exact approved objects.
- Failed cleanup preserves the correct accounting.
- Local and remote retention remain independent.
- All destructive actions have clear authorization boundaries.

---

## Phase 16 — External application definitions

Discover each new application folder directly under the selected Dropbox Support Inbox parent. After one-time setup, the installed Mac app monitors encrypted submissions without custom JSON, rebuilding, or restarting. Follow the [detailed design and failure cases](archive/development/application-definitions-plan.md). Supply verified onboarding steps for the Phase 17 adopter guide.

### Tasks

- Capture compatibility baselines for WsprryPi and QRSSMac. Replace fixed project choices with stable IDs and versioned definitions across storage, inspection, settings, filtering, and history. Preserve protected built-in validators, existing evidence, quarantine, and delivery permissions.
- Provide **Show Projects Folder** and **Reload Definitions** under Settings → Projects. On explicit reload, review staged JSON from each selected application’s optional `Configuration/` directory or local `~/Library/Application Support/Support Inbox/Projects/`. Preview and import bounded static icons and logos from optional `Branding/`. Exclude both directories from submission scanning. Review the selected batch, check synthetic samples for changed definitions, and apply approved snapshots atomically in the manual SQLite store. Branding-only updates require no archive sample. Preserve installed state on missing files, invalid edits, or cancellation.
- Implement the bounded standard ZIP profile, revision and rollback rules, manual case recovery, and backup coverage. Supply the template, schemas, fixtures, and operator instructions. Complete all five steps in the detailed design.
- Discover immediate application folders automatically without requiring custom JSON. Confirm stable project and local key bindings, monitor approved folders, reconcile partial pairs, and support manual encrypted import. Require explicit approval for each decryption attempt. Exercise interrupted setup across database, key, and folder permissions. Verify that missing receipts, conflicting evidence, and locked sessions cannot expose plaintext or trigger automatic decryption.
- Keep implementation and offline synthetic testing subject to separate Gate B authorization. Keep existing monitoring operational. Leave online provisioning, producer changes, remote grants, and post-release Phase 19 outside this phase.

### Acceptance

- On fresh and upgraded installations, create two previously unknown application folders under one simulated Dropbox parent with the same running build and no custom JSON. Verify independent discovery, setup, monitoring, encrypted and manual intake, staged JSON and branding imports, conflicting sources, invalid images, and optional local overrides. Inspect independent synthetic reports, distinguish identical filenames across projects, and recover history and eligible originals after restart and offline restore without the source folders. Require the matching receipt and fresh approval for encrypted reinspection.
- Pass the detailed failure matrix, including stale previews, interrupted commits, unsafe paths, rollback, quarantine, crossed pairs, key revocation, duplicate delivery, missed events, and folder replacement. Verify the [ADR-028](decisions/ADR-028.md) restrictions and both legacy compatibility suites. Confirm that local definitions grant no provider access.
- The independent [Case 26 walkthrough](development/phase-16-offline.md) is deferred until another project is added. Record build identity, checks, failures, and skipped work. Repeat adversarial review after corrections and carry the verified scenarios into Phase 18 regression testing.

---

## Phase 17 — Documentation

### Engineering documentation

- Reconcile the architecture, contracts, build and test instructions, deployment notes, and recovery procedures with the release candidate.
- Consolidate duplicate guidance, repair links, and label superseded procedures while preserving decision history and qualification evidence.

### Prospective adopter guide

- Use the [documentation regression criteria](archive/development/regression-criteria.md#phase-17--documentation). Verify the Phase 16 Dropbox folder setup, encrypted review, Branding and Configuration imports, optional Projects overrides, Reload Definitions, validation, and recovery workflow with a synthetic project.

- Link from the README to a guide explaining who the app serves, supported workflows, prerequisites, account requirements, costs, and privacy responsibilities.
- Walk through an offline evaluation with synthetic data. Explain what changes for live intake, current limitations, troubleshooting, and where to get help. Label QRSSMac online integration as deferred.

### Acceptance

- Verify links and follow both the engineering build instructions and the adopter walkthrough from a clean checkout. Record results and any steps that require separate authorization.
- Check that public examples contain no private data and distinguish available features from planned work.

---

## Phase 18 — Release qualification

**Owner decision · 22 December 2026.** Qualify the maintainer’s personal installation. No application binaries will be distributed. A developer using the source builds, signs, and installs their own copy and provisions their own infrastructure and credentials. See [ADR-016](decisions/ADR-016.md) and the [qualification record](release-qualification.md).

### Tasks

- Complete local functional, security, recovery, compatibility, and dependency checks, including [Phase 16 onboarding](#phase-16--external-application-definitions).
- Exercise isolated clean stores and upgrades. No fresh macOS account is available. Record that limitation without treating a new store as a new user.
- Measure local resource use and responsiveness. Test actual sleep and wake, including missed changes and duplicate suppression.
- Verify that a locally signed rebuild can retrieve an existing disposable Keychain identity and reopen its case. Verify revocation and cleanup.
- Document personal installation, recovery, developer responsibilities, and the limits of the existing controlled beta.

### Acceptance

- Required in-scope tests pass with no unresolved critical or high-severity security defect.
- The supported local environment and reproducible build procedure are documented.
- Retain the [controlled WsprryPi beta qualification](archive/qualification/phase-8-1-10-gate-j.md#activation-result) and [accepted risks](decisions/ADR-027.md). No additional provider activation or unrestricted intake is included.
- Binary distribution, Developer ID distribution signing, notarization, installer delivery, and publication are outside this phase. Historical publication gates confer no authority.

---

## Post-release work

## Phase 19 — QRSSMac producer integration

- **Objective:** Add secure submission support while preserving ordinary diagnostic ZIP export.

If the owner separately selects Phase 19, provision QRSSMac under the applicable gates and repeat the provider, storage, and Free-plan checks independently. Verify project isolation and combined operating limits. Require QRSSMac qualification, combined operating evidence, and explicit Gate H authorization to modify QRSSMac.

### Tasks

- Preserve the current diagnostic collector.
- Preserve existing native ZIP creation.
- Define explicit encrypted support submission.
- Implement age encryption.
- Implement receipt generation.
- Integrate the selected upload transport.
- Preserve screenshot and crash-report consent.
- Establish representative artifact-size limits.
- Support application-only and partial bundles.
- Maintain cancellation and local fallback.
- Update tester documentation and release notes.

### Acceptance

- Existing local ZIP export remains functional.
- Encrypted submissions are independently verifiable.
- No private decryption key is distributed.
- QRSSMac-specific limits are enforced.
- Collection failures remain diagnostically useful.
- Native UI and accessibility review is completed.

---

## Phase 20 — Automated Standard Report submissions

**Development complete.** Start with the [setup guide](integrate-your-app.md) for deployment. For the original scope, see the [implementation plan](development/phase-20-plan.md) and [phase prompt](development/phase-20-prompt.md). Use the [review map](../Services/Cloudflare/standard/README.md) to locate the independent Worker, client, and offline checks. Keep the existing producer deployments separate. The new path uses a dedicated App Folder with `/Reports`, local Dropbox desktop sync, and bounded upload sessions.

Separate live qualification requires the [developer walkthrough](integrate-your-app.md) from a fresh checkout with independent accounts, both admission paths, approved Mac decryption, local recovery after failed delivery, and Section 7.2 measurements on Free. Offline results do not close the external gates in Section 21.

---

# 20. Testing and qualification strategy

## 20.1 Test categories

| Category | Required coverage |
|---|---|
| Unit | Parsing, hashing, limits, state transitions |
| Contract | WsprryPi and QRSSMac compatibility |
| Integration | Complete local submission lifecycle |
| Security | Malformed data, traversal, replay, resource abuse |
| Recovery | Crashes, interrupted transfers, ambiguous provider responses |
| Performance | CPU, memory, disk, throughput, responsiveness |
| UI | Workflow, accessibility, appearance, error handling |
| External | Authorized Cloudflare and Dropbox qualification |
| Release | Packaging, signatures, installation, upgrades |

## 20.2 Required synthetic fixture sizes

Include at least:

- Zero bytes.
- One byte.
- 64 KiB.
- 128 KiB.
- 256 KiB.
- 512 KiB.
- 1 MiB.
- 4 MiB minus one byte.
- Exactly 4 MiB.
- 4 MiB plus one byte.
- 5 MiB.
- 10 MiB.
- 25 MiB minus one byte.
- Exactly 25 MiB.
- 25 MiB plus one byte.
- Applicable QRSSMac maximum minus one byte.
- Applicable QRSSMac maximum.
- Applicable QRSSMac maximum plus one byte.

Generate highly compressible and incompressible fixtures where appropriate.

Generate fresh test-only encryption identities.

Never use production diagnostic submissions in automated tests.

## 20.3 Adversarial cases

Mandatory cases include:

| Test | Expected behavior |
|---|---|
| Valid archive with altered receipt | Reject or quarantine |
| Receipt and archive replaced together | Detect mismatch against trusted declaration |
| Incorrect project identity | Reject |
| Incorrect encryption identity | Reject |
| Duplicate receipt keys | Reject |
| Unsupported receipt version | Reject |
| Wrong declared size | Reject |
| Truncated encryption stream | Reject |
| Corrupt final authentication tag | Reject |
| Oversized transfer with misleading headers | Stop within enforced limits |
| Correct prefix followed by excess bytes | No accepted oversized artifact |
| Concurrent upload with same authorization | Single authorized owner |
| Repeated completion | Idempotent outcome |
| Lost Dropbox append response | Reconcile before advancing |
| Lost Dropbox finish response | Reconcile destination |
| Replayed submission | No duplicate acceptance |
| Changed Dropbox revision | Invalidate stale verification |
| ZIP traversal | Reject |
| TAR traversal | Reject |
| Symbolic link archive entry | Reject |
| Decompression bomb | Stop within configured bounds |
| Disk exhaustion | Preserve recoverable state |
| Expired OAuth token | Refresh or request authorization |
| Revoked OAuth access | Stop affected processing |
| Missing private identity | Preserve encrypted submission |
| Power interruption | Recover safely |
| Prolonged offline period | Resume and reconcile |
| Cross-project object | Reject incorrect profile |

## 20.4 Performance testing

Measure:

- Idle CPU.
- Idle memory.
- Active hashing throughput.
- Dropbox download throughput.
- Maximum memory per artifact.
- Archive extraction memory.
- Peak staging disk consumption.
- Large inbox responsiveness.
- Launch latency.
- Sleep and wake recovery.
- Concurrent download behavior.
- Cloudflare invocation CPU.
- Cloudflare wall time.
- Durable Object operation counts.
- Actual SQLite row usage.
- Provider storage consumption.

Define local performance thresholds after recording the initial development baseline.

Avoid arbitrary performance claims until measurements exist.

## 20.5 Assessment and correction loop

At completion of every phase:

1. Compare implementation against approved requirements.
2. Perform an adversarial assessment.
3. Record confirmed findings by severity.
4. Correct defects within the authorized phase.
5. Rerun applicable tests.
6. Perform a fresh full assessment.
7. Review regressions and remaining risks.
8. Repeat until no further actionable findings remain within scope.

Document unresolved external dependencies, blocked validation, and accepted limitations separately.

Do not represent an incomplete runtime qualification as a passing result.

---

# 21. External execution authorization gates

The project must distinguish ordinary local development from activity affecting external accounts or production infrastructure.

| Gate | Scope |
|---|---|
| A | Repository initialization and local documentation |
| B | Local application implementation and synthetic testing |
| C | Read-only external account inspection |
| D | Project App Folder registration, qualification subtree, and scoped grants under separate approvals |
| E | Isolated Cloudflare deployment |
| F | Controlled external synthetic benchmarks |
| G | WsprryPi production integration |
| H | QRSSMac production integration |
| I | Remote cleanup and deletion testing |
| J | Production activation |
| K | Signing, notarization, and release publication |

Authorization for one gate does not automatically authorize later gates.

Previous authorization for WsprryPi's experimental benchmark does not establish continuing authorization for Support Inbox deployments or credential use.

Before requesting external execution authorization, provide:

- Exact purpose.
- Accounts involved.
- Credentials required.
- Resources to be created.
- Expected traffic.
- Maximum resource exposure.
- Expected financial cost.
- Public accessibility.
- Data sensitivity.
- Stopping conditions.
- Cleanup procedure.
- Verification procedure.

No real support submissions should be used for initial external qualification.

---

# 22. Architecture decision register

Maintain individual architecture decision records under:

```text
docs/decisions/
```

Initial proposed records:

| ID | Decision | Initial status |
|---|---|---|
| ADR-001 | Independent Support Inbox application | Selected |
| ADR-002 | Native Swift macOS implementation | Proposed |
| ADR-003 | Project-specific validation profiles | Selected |
| ADR-004 | Local cryptographic verification | Selected |
| ADR-005 | Dropbox as temporary transport storage | Selected |
| ADR-006 | Cloudflare Workers Free constraint | Required |
| ADR-007 | SQLite local persistence | Proposed |
| ADR-008 | Keychain credential storage | Selected |
| ADR-009 | Age implementation and identity handling | Open |
| ADR-010 | Bounded multi-request upload transport | Qualification required |
| ADR-011 | Authenticated submission declaration | Required, mechanism open |
| ADR-012 | QRSSMac receipt schema | Open |
| ADR-013 | Dropbox application and permission boundaries | [Temporary WsprryPi grants verified](decisions/ADR-013.md) |
| ADR-014 | Archive inspection isolation | Open |
| ADR-015 | Maintenance and local submission actions | Selected |
| ADR-016 | macOS signing and distribution | Personal builds only |
| ADR-017 | Repository software license | Owner decision |
| ADR-018 | GitHub integration | Deferred |
| ADR-019 | Project-owned Cloudflare deployments and static storage partitions | [Implemented locally, layout superseded by ADR-022](decisions/ADR-019.md) |
| ADR-020 | WsprryPi-first qualification and beta cutover | [Selected, execution pending](decisions/ADR-020.md) |
| ADR-021 | Cloudflare front end for GitHub-hosted APT releases | [Hosting split selected, routing proposed](decisions/ADR-021.md) |
| ADR-022 | One Dropbox App Folder per project | [Isolation reviewed, live writes blocked](decisions/ADR-022.md) |
| ADR-023 | Temporary WsprryPi qualification endpoint | [Removed after qualification](decisions/ADR-023.md) |
| ADR-024 | WsprryPi controlled beta activation | [Activated with zero issue allowances and no invitations](decisions/ADR-024.md) |
| ADR-025 | Shared Pi-side upload transport | [Implemented in WsprryPi, live deliveries verified, consent repair verified](decisions/ADR-025.md) |
| ADR-026 | Six-digit anonymous invitations and protocol eligibility | [Deployed, tester access pending](decisions/ADR-026.md) |
| ADR-027 | Automatic first issue grant and maintainer PINs | [Gate B complete locally](decisions/ADR-027.md) |
| ADR-028 | All diagnostic content remains untrusted | [Selected](decisions/ADR-028.md) |

---

# 23. Outstanding decisions

The following decisions do not prevent repository initialization or most offline development.

They must be resolved before their dependent implementation or production activities.

| Decision | Recommended starting position |
|---|---|
| Software license | Owner selection |
| Minimum macOS version | Current supported maintainer environment |
| Application bundle identifier | Dedicated reverse-DNS identifier |
| Dropbox access isolation | Confirm registration and folder names, separate grants, and effective App Folder isolation on the mixed-use account |
| Existing Dropbox content migration | Preserve in place until explicitly authorized |
| QRSSMac maximum upload size | Provisional 50 MiB pending evidence |
| Initial automatic decryption | Disabled |
| Automatic remote deletion | Disabled |
| GitHub integration | Deferred |
| Application distribution | None. Each developer builds and signs locally. |
| Project enrollment | Compiled, reviewed project profiles initially |
| Legacy ZIP intake | Explicit manual import |
| Public upload mechanism | Bounded sessions pending qualification |
| Branding and icon | Separate native macOS design exercise |
| Remote storage budget | Historical partition model in Section 6.6. No Dropbox account-space gate for support submissions. |

---

# 24. Risks and mitigations

| Risk | Severity | Mitigation |
|---|---|---|
| Unbounded Dropbox consumption | Critical | Enforce reservations and actual transfer bounds |
| Private-key disclosure | Critical | Keychain protection and isolated decryption |
| Malicious archive extraction | Critical | Strict validation and bounded isolation |
| False integrity acceptance | Critical | Independent hash and authenticated declaration checks |
| Unintended synced deletion | Critical | Verify the local pair and confirm both filenames |
| Cloudflare CPU overruns | High | Bounded requests and external qualification |
| Cloudflare daily quota exhaustion | High | Admission control and operational reserve |
| Cross-project submission confusion | High | Strict project and key binding |
| Changed provider object after verification | High | File identity and revision checks |
| Silent evidence loss | High | Durable state and conservative recovery |
| Receipt contract incompatibility | High | Differential producer/validator testing |
| Offline backlog growth | High | Monitor pending evidence, retain local exports after write failures, and reconcile partial pairs. Bounded public intake requires independent backpressure. |
| Excessive local disk consumption | High | Staging limits and free-space reserve |
| Sensitive notification leakage | Medium | Minimal notification content |
| Duplicate submissions | Medium | Durable idempotency |
| Dependency abandonment | Medium | Reviewed dependencies and documented replacements |
| QRSSMac legitimate archives exceeding limits | Medium | Project-specific measured limits |

---

# 25. Expected cost

The intended deployment assumes existing hardware, Dropbox capacity, and Apple development resources.

| Infrastructure | Expected incremental recurring cost |
|---|---:|
| Cloudflare Workers Free | $0 |
| SQLite-backed Durable Objects within Free limits | $0 |
| Dropbox within existing capacity | $0 |
| Local SQLite storage | $0 |
| Local cryptographic processing | $0 |
| macOS menu bar application | $0 |
| Keychain integration | $0 |
| Native notifications | $0 |
| Additional hosting | $0 |
| **Target monthly total** | **$0** |

This depends on actual provider entitlements, existing storage capacity, selected distribution method, and successful qualification.

Any proposed paid service, account upgrade, additional storage subscription, or distribution expense requires explicit authorization.

---

# 26. Definition of done

The [Phase 18 personal-use decision](#phase-18--release-qualification) governs current acceptance. The following broader production criteria remain reference material for future scope. QRSSMac integration and combined operation become requirements for the subsequent multi-project release.

Support Inbox reaches its full multi-project production objective when:

- The native menu bar application operates reliably.
- WsprryPi and QRSSMac submissions are independently recognized.
- Existing WsprryPi receipts remain compatible.
- Existing QRSSMac ZIP files can be inspected safely.
- New encrypted QRSSMac submissions are supported.
- Ordinary SHA-256 and Dropbox content hashes are verified locally.
- Authenticated decryption works with approved project identities.
- Unsafe archives are rejected.
- Submission state survives crashes and restarts.
- Offline recovery works.
- Remote storage consumption is demonstrably bounded.
- Local resource consumption is bounded.
- The selected Cloudflare transport passes Free-plan qualification.
- No production credentials or diagnostic contents appear in source control.
- Retention and cleanup protect unresolved evidence.
- Both producing applications retain local export capabilities.
- Required security, recovery, compatibility, and UI assessments pass.
- Operator and developer documentation accurately describe the delivered system.
- Required external qualifications have actually been completed.

Until remote storage and Free-plan qualification are established, the application may still be released for explicitly limited offline or existing-submission processing, provided its capabilities are described accurately.

---

# 27. Initial handoff prompt for the new project

Use the following prompt when opening the new project. Transfer this implementation plan into that session as its requirements document.

```text
Begin work on Support Inbox.

The GitHub repository is:

https://github.com/lbussy/Support-Inbox

The intended local checkout is:

Support-Inbox

The application name is "Support Inbox", including the space.
The repository name is "Support-Inbox".

Read the complete attached Support Inbox Comprehensive Implementation
Plan before acting. Treat it as the requirements authority.

This is an independent macOS application supporting WsprryPi and
QRSSMac diagnostic intake.

Proceed with Phase 1 only.

Verify the repository's actual state. Establish the independent local
checkout if necessary. Inspect all applicable repository instructions
and preserve existing work.

Initialize the repository structure and starting documentation defined
in Section 18 of the implementation plan.

Save the complete implementation plan as:

docs/implementation-plan.md

Create a comprehensive AGENTS.md appropriate to the project and its
security, privacy, execution, documentation, UI, and validation
requirements.

Create the initial README.md, ROADMAP.md, SECURITY.md,
CONTRIBUTING.md, CHANGELOG.md, .gitignore, .gitattributes,
.editorconfig, documentation index, architecture documentation,
threat model, existing-project integration documentation, Cloudflare
Free budget, storage abuse prevention requirements, testing strategy,
and other Phase 1 starting files.

Use meaningful initial content. Do not populate the repository with
empty application implementations or fabricated completion claims.

Inspect the following existing repositories as read-only references.

WsprryPi experimental worktree:

WsprryPi (historical qualification worktree)

Branch:

codex/support-intake-qualification

QRSSMac:

QRSSMac

Read the relevant existing diagnostic contracts, production source,
qualification requirements, experimental assessments, benchmark
evidence, and maintainer inspection implementation identified in
Section 3 of the plan.

The WsprryPi qualification work contains untracked experimental
evidence. Preserve it. Do not assume a fresh checkout contains all
required materials.

Reconcile consequential assumptions against actual source. Record
any discrepancies, unresolved decisions, or unavailable evidence in
the new project's documentation.

Keep the existing WsprryPi and QRSSMac repositories unchanged.

Do not access private diagnostic submissions.

Do not retrieve credentials.

Do not access Dropbox or Cloudflare accounts.

Do not deploy anything.

Do not create external service resources.

Do not run external benchmarks.

Do not enable paid services.

Do not implement the application or begin Phase 2.

Do not select a software license without owner direction.

Do not stage, commit, push, publish, or create a pull request.

Keep prose paragraphs on one physical Markdown source line.
Use the Oxford comma.

Once repository initialization is complete, perform a comprehensive
adversarial assessment against the implementation plan.

Correct confirmed deficiencies within Phase 1.

Perform another complete assessment and repeat the assess-fix-assess
loop until no further actionable issues remain within the authorized
scope.

Verify documentation links, repository structure, repository status,
whitespace, security boundaries, consistency, and completeness.

Report:

- Repository location, branch, and working-tree state.
- Files created.
- Existing source revisions inspected.
- Existing evidence reconciled.
- Architecture decisions recorded.
- Outstanding decisions.
- Security and privacy findings.
- Validation performed.
- Documentation impact.
- Anything that remains incomplete.
- Exact recommended next implementation phase.

Stop after Phase 1.
```

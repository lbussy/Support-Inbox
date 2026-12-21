# Support Inbox TODO

**17 December 2026 · Owner decision for support submissions.** Do not check Dropbox account space, request a temporary quota grant, or require a fresh storage reading before opening intake, issuing invitations, or accepting submissions. This supersedes earlier preflight and admission instructions. Keep project limits and existing access controls. If Dropbox rejects a write, report the failure and preserve the local export.

**WsprryPi controlled beta update.** The deployed Worker no longer applies daily or cumulative submission limits to invitation or issue requests. Keep the historical counters, per-issue allowances, single-use PINs, expiry, guess limits, and per-artifact checks. Earlier references to daily slots and pair reservations describe previous policy. Generation 9 uses protocol 2 with a nonrestrictive required SemVer field (`0.0.0-0`). Option B passed controlled live verification with WsprryPi RC.2.4. [Gate J](docs/phase-8-1-10-gate-j.md#activation-result) enabled one automatic submission per valid open WsprryPi issue and up to five concurrent single-use PINs for follow-ups and private contacts.

▧ Open · ⏳ In progress · ✅ Complete

| Phase | Status | Work |
|---:|:---:|---|
| 0 | ✅ | Repository initialization and source reconciliation |
| 1 | ✅ | Contracts, threat model, and synthetic test infrastructure |
| 2 | ✅ | Native macOS application foundation |
| 3 | ✅ | Local persistence and processing coordinator |
| 4 | ✅ | Cryptographic verification |
| 5 | ✅ | Archive inspection and project profiles |
| 6 | ✅ | Dropbox discovery and read-only intake |
| 7 | ⏳ | Cloudflare upload coordination and storage qualification |
| 8 | ✅ | WsprryPi producer integration (local Gate G) |
| 8.1 | ✅ | WsprryPi controlled beta active · live invitation verified · legacy issuer URLs retired |
| 8.2 | ✅ | [Live WsprryPi inbox](docs/development.md#use-the-wsprrypi-inbox) by default · privately installed and verified |
| 9 | ▧ | QRSSMac producer integration |
| Before 10 | ✅ | [Permanent archive containment](docs/decisions/ADR-028.md) · [Local checks and reassessment](docs/testing.md#pre-phase-10-archive-review) complete |
| 10 | ▧ | [Retention, cleanup, and maintenance](docs/development/phase-10-prompt.md) |
| 11 | ▧ | Release qualification |

### Phase 8.2 — Live Mac inbox

- ✅ [Local implementation](docs/development/live-inbox-prompt.md) uses the existing WsprryPi reader and manual inspector for issue and PIN pairs. Refresh, monitoring, menus, counts, and activity share reader state. Only explicit demo mode loads samples.
- ✅ [Upstream compatibility](docs/existing-project-integration.md#current-compatibility-pins) and offline shell checks passed. Gate J verified the delivery service separately.
- ✅ 21 December 2026 · Installed the privately signed Release build. Restored the missing monitoring preference from the matching readiness backup. Verified unattended Keychain access, issue and PIN rows, and an automatic refresh five minutes after launch. Retained the previous signed app for rollback. No remote deletion.

### Phase 7 progress — WsprryPi first

The owner cancelled 7.7. The 7.6 pilot and [7.8 cleanup](docs/phase-7-authorization.md#phase-78-cleanup) are complete. The [7.9 review](docs/decisions/ADR-020.md#phase-79-wsprrypi-decision) is complete. [Phase 8 local integration](docs/phase-8.md) is complete under Gate G. The [controlled beta](docs/phase-8-1.md#activation-result) is active. Unrestricted public intake remains disabled.

- ✅ 7.1 Local coordinator simulation
- ✅ 7.2 Read-only account discovery (Gate C)
- ✅ 7.3 [Offline experimental Worker and verification harness](docs/phase-7-worker.md) (Gate B)
- ✅ Option A [WsprryPi Gate C review](docs/phase-7-authorization.md#wsprrypi-gate-c-snapshot). Active zone in the project account, beta issuer in the personal account.
- ✅ 7.4 WsprryPi Dropbox configuration and assessment (Gate D). Gate D excluded live writes. [Gate J later verified delivery](docs/phase-8-1.md#live-invitation-verification).
  - ✅ 7.4.1 Inspect existing registrations
  - ✅ 7.4.2 Verified `files.content.read` and `files.metadata.read` on WsprryPi Support Intake. Tested the [localhost callback](docs/dropbox-integration.md#local-oauth-callback) locally and verified its registration after reload. These checks apply only to the prior Full Dropbox registration.
  - ✅ 7.4.3 Created and [verified locally](docs/phase-7-authorization.md#phase-743-folder-verification) the empty Dropbox directory `/Project Support/_Qualification/WsprryPi/Incoming/` under Gate D.
  - ✅ Adopt [one App Folder per project](docs/decisions/ADR-022.md). Protect unrelated registrations and preserved directories.
  - ✅ Gate B · Implemented App Folder routing, separate synthetic grants, and namespace-bound storage. [Offline regression and recovery checks passed](docs/option-a.md#app-folder-review).
  - ✅ 7.4.4 [WsprryPi App Folder and temporary grants verified](docs/phase-7-authorization.md#phase-744-app-folder-transition).
    - ✅ Verified the new WsprryPi App Folder registration, callback, branding, and relocation.
    - ✅ Verified exact writer and reader scopes and concurrent metadata access. No tokens retained.
    - ✅ Created `_Qualification/Incoming/` locally. Fresh reader and writer grants returned the same Dropbox folder ID.
  - ✅ 7.4.5 [Assessed access isolation and mixed-account risks](docs/phase-7-authorization.md#phase-745-isolation-assessment). The assessment originally required fresh capacity evidence, bounded beta and unrelated usage, and owner review of writer access before live testing.
- ✅ 7.5 WsprryPi preparation and isolated deployment
  - ✅ Gate B · [Single-project adapter and offline regression review](docs/option-a.md#phase-75-wsprrypi-only-rehearsal).
  - ✅ 7.5.E1 · Gate C read-only account refresh.
  - ✅ 7.5.E2 · Gate B [local controls and manifest](docs/phase-7-5-e2.md) aligned with [temporary token-protected access](docs/decisions/ADR-023.md).
  - ✅ Gate E · [Revision 12 functional controls passed](docs/phase-7-5-e3.md#revision-12-outcome). Stop latch engaged. URL disabled and token revoked. Gate E excluded provider writes and Gate F.
- ✅ 7.6 WsprryPi controlled direct upload pilot
  - ✅ Restored [direct Dropbox links](docs/phase-7-6.md) locally and checked both synthetic sizes offline.
  - ✅ Added Mac discovery and review of the original filename pairs.
  - ✅ [Live verification, 16 December 2026 UTC](docs/phase-7-6.md#live-execution) · 64 KiB and 25 MiB bundles and both receipts matched on independent readback across separate attempts. Intermittent 403 responses remain unexplained.
  - ✅ Disabled the Worker, removed secret bindings, and revoked temporary credentials. Public intake and paid services remain off. CPU and pre-storage bounds remain unqualified.
- ✅ 7.8 Gate I cleanup · 16 December 2026 UTC
  - ✅ Removed the temporary Gate E Worker after confirming both URLs were disabled and no custom routes were attached. Refreshed WsprryPi inventories showed only the restored `wsprrypi-support` Worker at `support.wsprrypi.net` and its `Inbox` namespace. Left the personal-account beta issuer untouched.
  - ✅ Checked both filename pairs, file sizes, and synthetic issue identifiers. Each ciphertext SHA-256 matched its receipt. Dropbox confirmed four deletions (26,281,288 bytes). The synced qualification directory remains present and empty.
- ✅ 7.9 WsprryPi evidence review complete · **Controlled beta development exception approved.** Both live pairs passed. Direct links lack pre-storage byte enforcement, and direct issuance CPU remains unverified.
  - ✅ The functional pilot satisfies the evidence prerequisite for browser and SSH development only. Retain manual review and local export. Separate approvals subsequently covered activation and legacy URL retirement.

### Phase 8 progress — WsprryPi controlled beta

- ✅ Reconcile the signed browser handoff and digest-pinned SSH package with the direct issuer.
- ✅ Verify explicit issue upload consent, both client paths, manual fallback, signed configuration, and operator guidance locally.
- ✅ Operator manual merged into devel through [WsprryPi-Docs PR #39](https://github.com/WsprryPi/WsprryPi-Docs/pull/39). The support overview and Maintenance guide cover private invitations and issue-based delivery.

### Phase 8.1 — WsprryPi activation

- ✅ Prepare the read-only Mac connection, direct pair inspection, and [original activation request](docs/phase-8-1.md#historical-authorization-request) locally.
- ✅ 8.1.1–2 · [Preflight](docs/phase-8-1.md#original-execution-log) verified capacity, production folder, reader, and independent writer refresh.
- ✅ Verify account capacity, create Incoming locally, confirm folder sync, verify the existing support domain and TLS, and confirm zero old issuer allowances.
- ✅ Create [WsprryPi test issue #493](https://github.com/WsprryPi/WsprryPi/issues/493) and install the signed private Mac build. Issue allowances were closed at that stage.
- ✅ 8.1.3–5 · Support hostname, deployed SSH package, controlled Worker, signed reader, and restart verified. Reader paused during recovery.
- ✅ Both original deliveries passed. [Manual fallback blocked activation](docs/phase-8-1.md#operational-results). Signed rollback and Worker shutdown verified.
- ✅ [Case isolation repair merged into devel](https://github.com/WsprryPi/WsprryPi/commit/322a631a0bcfaca9a832651fe9d43bdc36c1dc24). Local producer regressions reported passing.
- ✅ [Select shared Pi-side delivery](docs/decisions/ADR-025.md) with the normal HTTP LAN console.
- ✅ 8.1.6 · [Shared uploader merged at 710aac7e](docs/phase-8-1.md#gate-g-result). CI passed 29/29 and two local package builds matched.
- ✅ 8.1.7 · [Both live paths verified](docs/phase-8-1.md#gate-j-verification-attempt), including case separation, restart, and closure. Anonymous fallback reached the manual redirect without uploading. [Browser consent repair verified](docs/phase-8-1.md#browser-consent-repair).
- ✅ 8.1.8 · [Gate J activation](docs/phase-8-1.md#activation-result) · Zero issue allowances and zero active invitations.
  - ✅ Select [six-digit anonymous invitations and protocol eligibility](docs/decisions/ADR-026.md).
  - ✅ [WsprryPi local candidate](docs/invitations.md#producer-return) · Reviewed the producer handoff and verified both SSH command forms, the synthetic protocol and recovery policies, and Worker compatibility offline.
  - ✅ Support Inbox · [Gate B local implementation](docs/invitations.md) covers invitation management, atomic redemption, guess throttling, anonymous pairing, protocol checks, and synthetic uploader interoperability.
  - ✅ [Gate G integrated](docs/invitations.md#final-gate-g-evidence) · devel `387897fd`, 29/29 CI jobs, both final packages verified, and shared uploader matched Gate B.
  - ✅ Gate B · [24-hour single-use PINs and 2099 policy](docs/invitations.md#long-lived-policy) verified offline with the merged console validator and packaged SSH verifier. Signing changes and key rotation are on demand.
  - ▧ In the next WsprryPi release notes, explain how testers can submit one support bundle per valid open WsprryPi GitHub issue or use a one-time maintainer PIN for a follow-up or private submission.
  - ✅ Gate J preflight · Confirmed capacity and the closed legacy File Request, staged signed recovery, verified all three hosted packages, and resumed five-minute read-only monitoring.
  - ✅ Verified generation 7, denial controls, and Cloudflare credential revocation. No PIN, upload link, or diagnostic transfer was issued during generation 7 activation.
  - Historical record only, no retry. First disposable Dropbox capacity check returned HTTP 400. Immediate revocation is unconfirmed for that attempt. The successful retry was revoked. See [access reconciliation](docs/phase-8-1.md#activation-result).
- ✅ 8.1.9 · [Retired legacy issuer URLs](docs/phase-8-1.md#legacy-issuer-retirement). Verified shutdown, replacement packages, and signed policy. Preserved recovery state.
- ✅ [Live rc.2.3 invitation](docs/phase-8-1.md#live-invitation-verification) · Removed beta count ceilings, verified one anonymous delivery, and completed authenticated inspection.
- ✅ [Option B](docs/implementation-plan.md#option-b) · Deployed the Worker and verified both released upload paths through [Mac inspection and byte comparison](docs/phase-8-1.md#option-b-verification). The test allowance is closed.
- ✅ [8.1.10 policy and design assessment](docs/decisions/ADR-027.md) · Gate B covered local work only.
- ✅ [8.1.10 local implementation and assessment](docs/phase-8-1-10.md) · Gate B, synthetic inputs only.
  - ✅ Verify open WsprryPi issues and atomically charge one lifetime grant. Preserve prior usage and remove manual approval from the future path.
  - ✅ Support concurrent maintainer PINs for private contacts and follow-ups, with individual status and revocation.
  - ✅ Add optional Mac contact notes, late issue linking, delivery history, storage reporting, and partial-transfer review.
  - ✅ Exercise frozen console and SSH upload helper paths, migration, replay, provider failures, shutdown, and recovery offline. Repair and reassess.
  - ✅ Owner accepted residual Dropbox storage risk for both issue and PIN grants under ADR-027.
- ✅ [Q810 R19 · Gates C, E, and F](docs/phase-8-1-10-qualification-r19.md#accepted-closeout) · All three authorization workflows passed with simulated links. Owner accepted the F shutdown 403 after independent containment verification. Closed without rerun.
- ✅ [Synthetic Dropbox delivery](docs/phase-8-1-10-delivery.md) · B, C, D and F passed. All three pairs verified. No production activation or remote deletion.
- ✅ [Readiness assessment 1](docs/phase-8-1-10-readiness.md#result) · Signed reader installed. Writer and capacity findings carried into the final assessment.
- ✅ [Final assessment 1](docs/phase-8-1-10-final.md#result) · Owner accepted [both controlled exceptions](docs/decisions/ADR-027.md#controlled-activation-exceptions).
- ✅ [Gate J activated](docs/phase-8-1-10-gate-j.md#activation-result) · Automatic issues and five concurrent PINs live. Both production pairs received and decrypted.

Earlier Q810 attempts (historical, superseded by R19)

- [Q810 revision 18](docs/phase-8-1-10-qualification-r18.md) · C passed. E stopped during scripts handoff. Grant revoked, production unchanged. Direct masked transfer passed offline for both roles. Superseded by R19.
- [Q810 revision 17](docs/phase-8-1-10-qualification-r17.md) · C stopped when the dashboard showed 16 requests instead of 15. No grants issued or Workers changed. R18 removes the count requirement.
- [Q810 revision 16](docs/phase-8-1-10-qualification-r16.md) · C and E passed. F verified malformed and closed-issue rejections, then stopped at `query.count` with three reported events. Shutdown and denial verified, both grants revoked, and production unchanged.
- [Q810 revision 15](docs/phase-8-1-10-qualification-r15.md) · C passed. E stopped at `pair.type` after the authenticated probe. Shutdown acknowledged, denial 404, grants revoked, and production unchanged. F did not run.
- [Q810 revision 14](docs/phase-8-1-10-qualification-r14.md) · Both grants and prior modules verified. E stopped at query.noticeShape. Closure verified. Immediate grant verification passed offline. Rebaseline before fresh authorization.
- [Q810 revision 13](docs/phase-8-1-10-qualification-r13.md) · Closed in E at query.messagesPresent. Stop acknowledged and grants revoked. Core OFF module read returned 404 (10071).
- [Q810 revision 12](docs/phase-8-1-10-qualification-r12.md) · C and both grants passed. E stopped at control.transport. Management closure and revocation verified. Object state uncertain.
- [Q810 revision 11](docs/phase-8-1-10-qualification-r11.md) · Closed at the core Settings text wait in C. No credentials issued on that attempt. Superseded by revision 12.
- [Q810 revision 10](docs/phase-8-1-10-qualification-r10.md) · C passed. E verified reuse and stopped at telemetry `query.response` (HTTP 200). Closure verified. F pending. See revision 11 for offline recovery.
- [Q810 revision 9](docs/phase-8-1-10-qualification-r9.md) · Dedicated session verified. Gate C stopped on four applications instead of three. No grants issued. Inventory rules superseded by revision 10.
- [Q810 revision 8](docs/phase-8-1-10-qualification-r8.md) · Dedicated session passed C. E stopped at `inventory.envelope` before mutation. Both grants revoked and closure verified. Further qualification requires fresh authorization. Gates I and J remain separate.

### Option A — original offline baseline complete

- ✅ Record [ADR-019](docs/decisions/ADR-019.md) and update the [authorization plan](docs/phase-7-authorization.md) with separate campaign limits and retained pilot liabilities.
- ✅ Run one coordinator codebase with separate local Workers, credentials, and SQLite ledgers. Test concurrent grants, receipt-inclusive ceilings, stale headroom, reallocation, and rollback.
- ✅ Tested the former Worker, Mac discovery, and fixture layout on `/Project Support/<project>/Incoming/`. See the [new App Folder results](docs/option-a.md) for the current layout.
- ✅ Validate aggregate reporting and run [offline regressions](docs/option-a.md). Verify the unsigned Debug build in Xcode.
- ✅ Reconciled the [historical storage model](docs/implementation-plan.md#66-storage-reservation-accounting). The proposed partitions and account floor are not WsprryPi beta admission checks. Preserve local exports and report rejected writes.
- ✅ Verified the WsprryPi App Folder, separate writer and reader access, and [live delivery](docs/phase-8-1.md#live-invitation-verification). No Dropbox space lookup or quota grant is required.

### Deferred and separately authorized work

- ✅ [Controlled beta cutover](docs/phase-8-1.md#activation-result) completed without tester access. Legacy endpoint retirement followed in 8.1.9.
- ▧ QRSSMac qualification and combined operation remain deferred. Verify project isolation and applicable limits before closing Phase 7.
- ▧ WsprryPi distribution work outside support qualification. Validate [Cloudflare HTTPS redirects to GitHub-hosted APT releases](docs/decisions/ADR-021.md) and keep signing separate.

See [the selected architecture](docs/implementation-plan.md#5-system-architecture) and [storage policy](docs/implementation-plan.md#66-storage-reservation-accounting). [Provider and Free-plan qualification](docs/upload-qualification.md) remain open for unrestricted public intake, which stays disabled.

[Roadmap](ROADMAP.md) · [Implementation plan](docs/implementation-plan.md)

# Option A · Local qualification report

For Phase 7.6, restore the original issue-specific WsprryPi temporary upload links for controlled beta use only. The Worker limits link issuance. It cannot enforce uploaded byte counts before storage. Unrestricted public intake remains disabled. The previous session pilot stopped before transfer and its authorization does not carry over. Earlier session deployment instructions and digests below are historical.

The production candidate revision passed the four offline rehearsals with shared model source SHA-256 `5cfd003169c2d361e3a6535fd1325b0f7cf97e77b67978462f1b2c57d4658614`. This identifies the regression model only.

The [Phase 7.6](phase-7-6.md) shared ledger and provider changes passed both project rehearsals with offline Worker source SHA-256 `c9f12b495ffe236b34904be8a682f80b8792c63fc635ba4bce2ba7d32a58fc7a`. This digest excludes the separate upload bundle.

**15 December 2026 · Gate B only.** The [current plan](../../implementation-plan.md) and [ADR-019](../../decisions/ADR-019.md) replace the [Phase 7.3 single-ledger rehearsal](phase-7-worker.md) for future work. Each project runs the same code with a distinct identity and allocation. All results below use synthetic input and local storage. Unrestricted public intake remains disabled.

The [ADR-022](../../decisions/ADR-022.md) rerun used Worker source SHA-256 `70a28b161fcbf966ee6b873288be71f5da83301edc99167aa490c6b9df28e162`. The historical digests below describe older layouts. The new pilot reproduced the same counts. No stored pairs, credentials, or cursors were migrated.

## Phase 7.5 WsprryPi-only rehearsal

**15 December 2026 · Gate B complete for local preparation only.** Run the [offline launchers](../../../Services/Cloudflare/README.md) with the pinned binary. The `wsprrypi` selector generates a single private Worker target and SQLite namespace, a synthetic storage service with separate writer and read-only entry points, and a driver with a signing public key. No QRSSMac service, database, or grant is provisioned. The negative tests still send foreign project inputs. The default launcher repeats these trials and retains both two-project regressions in separate scratch directories.

| Identity | SHA-256 |
|---|---|
| Worker source | `f131d1c7ad49b2c5c11449ee940a0538b8dd72ef253a5cd9aaaec1407f58d339` |
| pi-controls | `189b0bbbabb095cb1cf199ebfb27d5e56b2465fa44cafe24f353640eb1202ef4` |
| pi-pilot | `a402a6495615d6ba51916c1d450993c52f0f36f7e2e58850c65c52e5ff549a27` |

The [generator](../../../Services/Cloudflare/tests/build.mjs) uses the Worker source recipe below. Each trial digest also includes the run name and ordered build, driver, sink, and verifier module hashes. Generated credentials, clock values, shell launcher, and runtime binary are outside those digests. The launcher verifies the runtime separately. Standalone and default runs agreed. The larger run reported 150,796 KiB in private scratch before cleanup.

### Local controls and resource counts

The [adapter](../../../Services/Cloudflare/src/provider.mjs) sends bounded upload-session and receipt requests and JSON metadata lookups to private bindings on reserved invalid hosts. The [reader](../../../Services/Cloudflare/tests/verifier.mjs) checks signed references, revision-bound downloads, returned file metadata, and exact bytes. The local storage service models sequential offsets, per-call hashes, and strict add-only commits. These are synthetic assumptions. Worker payloads simulate ciphertext with an age prefix. Only the separate compatibility harness used encrypted fixtures.

| Single-project pilot | Measured locally | Proposed F1 cap |
|---|---:|---:|
| Driver calls to Worker | 112 | 180 |
| Metered provider operations | 117 | 250 |
| Driver payload including two receipt passes | 26,282,598 bytes | 28 MiB |
| Committed and independently read back, each | 26,281,267 bytes | 28 MiB |

The 64 KiB canary and 25 MiB sample used 101 units of at most 256 KiB. The provider count includes 101 unit calls, four commits, eight metadata calls, and four downloads. A denied write-route probe at the reader entry point precedes metering. Budget denials, headers, control traffic, retries, and protocol overhead separately before external work. No inference about Cloudflare CPU, Durable Object cost, or Dropbox storage accounting follows from these counts.

The fixed synthetic sample starts at 1,800 MiB free and deducts 64 MiB beta exposure, 32 MiB unrelated growth, and 16 MiB additional reserve. The ledger protects the 1 GiB floor and the full 250 MiB peer allowance. The 28 MiB campaign ceiling still binds. Admission preserves the original observation time and each write rechecks expiry. Stale observations stop the run. These example reserves do not establish actual liabilities.

### Review and regression evidence

- Corrected timestamp renewal on admission, restricted origins, separated credential roles, and added checks for foreign namespaces, production paths, offsets, and response metadata. The driver checks reporter response fields for accidental disclosure.
- Controls verified a 320 KiB pair, concurrent ownership, and charged quarantine after a lost finish. Recovery now inspects the reserved destination when finish evidence is absent. Conflicting metadata triggers quarantine. A matching object alone cannot prove ownership or permit another commit.
- All 47 Node tests passed, along with 24 size trials and both two-project Worker regressions. The offline contract run passed 11 tests, three encrypted coordinator pairs, 121 receipt comparisons, 57 unsafe archive rejections, and 34 verification scenarios per project.
- The [7.4.5 hold](phase-7-authorization.md#phase-745-isolation-assessment) remains. The private local bindings are simulation-only. [ADR-023](../../decisions/ADR-023.md) selects a temporary token-protected endpoint for external qualification. Real grant provisioning, transport behavior, current headroom, beta liabilities, independent shutdown, and telemetry remain unverified. No live credentials, account changes, remote traffic, or deployment configuration were used. The later [Gate E functional run](phase-7-5-e3.md#revision-12-outcome) verified independent shutdown. F1 requires separate authorization.

## App Folder review

Both simulated registrations accept the same relative API directories. Each project has separate reader and writer credentials. The synthetic provider checks the grant against the expected namespace, isolates objects by namespace and path, and verifies session ownership. Control tests stored different bytes at an identical path in both projects, checked independent metadata, and rejected swapped grants and a foreign session. These direct provider controls run outside the pilot totals.

Swift, Node, and Python check the same WsprryPi intake [namespace vector](../../../Contracts/Common/declaration.md#local-binding-version-2). The initial Swift run exposed a foreign receipt advancing a cursor after both projects adopted identical roots. Discovery now rejects foreign file prefixes before saving a page. Regression tests also cover changed registrations, mismatched OAuth clients and accounts, identical roots, and restart with a stale destination. The ledger preserves outstanding charges when the namespace is absent or incorrect. The final review added namespace binding to admission proofs and verified rejection even under the same signing key. A rejected change page now blocks stale evidence through restart and retries from the prior cursor.

## Reproduction and limits

Use the [offline launchers](../../../Services/Cloudflare/README.md) with Node 26.15.0 and pinned workerd 1.20261203.1. The [generator](../../../Services/Cloudflare/tests/build.mjs) hashes the compatibility setting for 2026-11-01 and the ordered paths and byte digests of worker, provider, coordinator, ledger, partition, and contract. The original source SHA-256 was `7bbf0097b98898e8c35b49fb3a083a9cb2ec132331eb12c2daf230db8336fd7b`. Both offline trials were repeated with `/Project Support/` and source SHA-256 `6cb3cd3e026778818a279c471a14028c2033ae4b41156779d045dc30b07b7f9a`. Counts below were unchanged. The two-project rehearsal remains offline only. The digest excludes disposable identities, test bindings, and the synthetic provider service. Allow space for roughly 147 MiB of observed workerd scratch plus margin. The launchers remove their private temporary trees.

Two private services have independent SQLite namespaces and disposable credentials. Their common storage double checks session and project ownership. A separate reader verifies metadata and content. Controls exercised simultaneous 320 KiB uploads, cross-project access, operator authorization, expiry, replay, renewal, cancellation, uncertain completion, quarantine, and signature tampering. A fresh pilot used 256 KiB units.

| Pilot project | Ciphertext sizes | Units | Driver calls | Submitted bytes including both receipt passes |
|---|---|---:|---:|---:|
| WsprryPi | 64 KiB and 25 MiB | 101 | 112 | 26,282,598 |
| QRSSMac | 50 MiB | 200 | 207 | 52,430,006 |

Committed storage totaled 78,710,670 bytes including one copy of each receipt. Driver calls include two denied operator requests. These local counts cannot establish provider billing, remote storage behavior, or Cloudflare CPU compliance.

## Regression and assessment

- All 41 Node tests passed, including rejection of a previous destination without releasing its charge. The [partition tests](../../../Services/Cloudflare/tests/partition.test.mjs) exercise independent grants, receipt-inclusive ceilings, headroom, reallocation, and stale handles. All 24 size trials matched the expected unit and charge counts across 2,258 units.
- The offline contract run passed 11 tests with three encrypted synthetic pairs covering WsprryPi browser and SSH receipts and the QRSSMac manifest. It included 121 differential checks and 57 unsafe archive rejections. The preserved qualification sources and both producer checkouts remain unchanged.
- DropboxIntegration passed 21 tests per configuration with all networking denied. The [localhost-only run](../../testing.md#explicit-localhost-callback-check) passed all 22 tests in Debug and Release, including synthetic IPv4 and IPv6 returns. The [Mac report](../../../Packages/DropboxIntegration/Sources/DropboxIntegration/Capacity.swift) requires already authenticated inputs. It withholds the total for missing, stale, mismatched, or overallocated reports, even when current use is low. It checks each project share independently, including pilot and extended limits. Only a later intake generation allows a revised project allocation within the combined pool. Live polling and report presentation remain outside this rehearsal. The simulated app uses a separate store to avoid reusing earlier discovery cursors. No files were migrated.
- All eight interruption scenarios passed recovery checks. An initial nested sandbox blocked package resolution. The unsigned Debug build then passed with Xcode’s own sandbox, local packages, automatic package resolution disabled, and package updates skipped. Interactive UI validation was not performed.

The review found that equal additional 64 MiB campaign shares could block the QRSSMac maximum plus 49 smaller 320 KiB submissions and receipt traffic. The [proposed limits](phase-7-authorization.md) now divide the additional 128 MiB into 52 and 76 MiB. F1 liabilities remain charged. A limit of 60 new grants per deployment cannot supply 100 independent authorization samples per deployment. Record incomplete coverage unless a revised matrix receives separate approval.

## Stopping point

The provisional 200 and 250 MiB project allocations leave 50 MiB unavailable. The synthetic account floor is 1 GiB. Verify actual capacity, unrelated usage, and each account's workload including APT before relying on these assumptions. Offline checks cannot establish real Dropbox isolation, concurrent grant behavior, signed Keychain persistence, or an approved source of account capacity evidence. See [Gate D](phase-7-authorization.md#phase-744-app-folder-transition) for subsequent live grant evidence. A partially completed transfer of capacity requires reconciliation with both participants paused. The offline rehearsal made no external changes. Follow the [authorization gates](phase-7-authorization.md) before external work.

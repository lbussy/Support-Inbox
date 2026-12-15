# Option A · Local qualification report

**15 December 2026 · Gate B only.** The [current plan](implementation-plan.md) and [ADR-019](decisions/ADR-019.md) replace the [Phase 7.3 single-ledger rehearsal](phase-7-worker.md) for future work. Each project runs the same code with a distinct identity and allocation. All results below use synthetic input and local storage. Public intake remains disabled.

[ADR-022](decisions/ADR-022.md) supersedes the shared-root layout tested here. Retain these measurements as historical evidence. Repeat the rehearsal after local App Folder alignment.

## Reproduction and limits

Use the [offline launchers](../Services/Cloudflare/README.md) with Node 26.15.0 and pinned workerd 1.20261203.1. The [generator](../Services/Cloudflare/tests/build.mjs) hashes the compatibility setting for 2026-11-01 and the ordered paths and byte digests of worker, provider, coordinator, ledger, partition, and contract. The original source SHA-256 was `7bbf0097b98898e8c35b49fb3a083a9cb2ec132331eb12c2daf230db8336fd7b`. Both offline trials were repeated with `/Project Support/` and source SHA-256 `6cb3cd3e026778818a279c471a14028c2033ae4b41156779d045dc30b07b7f9a`. Counts below were unchanged. The two-project rehearsal remains offline only. The digest excludes disposable identities, test bindings, and the synthetic provider service. Allow space for roughly 147 MiB of observed workerd scratch plus margin. The launchers remove their private temporary trees.

Two private services have independent SQLite namespaces and disposable credentials. Their common storage double checks session and project ownership. A separate reader verifies metadata and content. Controls exercised simultaneous 320 KiB uploads, cross-project access, operator authorization, expiry, replay, renewal, cancellation, uncertain completion, quarantine, and signature tampering. A fresh pilot used 256 KiB units.

| Pilot project | Ciphertext sizes | Units | Driver calls | Submitted bytes including both receipt passes |
|---|---|---:|---:|---:|
| WsprryPi | 64 KiB and 25 MiB | 101 | 112 | 26,282,598 |
| QRSSMac | 50 MiB | 200 | 207 | 52,430,006 |

Committed storage totaled 78,710,670 bytes including one copy of each receipt. Driver calls include two denied operator requests. These local counts cannot establish provider billing, remote storage behavior, or Cloudflare CPU compliance.

## Regression and assessment

- All 38 Node tests passed, including rejection of a previous destination without releasing its charge. The [partition tests](../Services/Cloudflare/tests/partition.test.mjs) exercise independent grants, receipt-inclusive ceilings, headroom, reallocation, and stale handles. All 24 size trials matched the expected unit and charge counts across 2,258 units.
- The offline contract run passed 11 tests with three encrypted synthetic pairs covering WsprryPi browser and SSH receipts and the QRSSMac manifest. It included 121 differential checks and 57 unsafe archive rejections. The preserved qualification sources and both producer checkouts remain unchanged.
- DropboxIntegration passed 15 tests each in debug and release. The [Mac report](../Packages/DropboxIntegration/Sources/DropboxIntegration/Capacity.swift) requires already authenticated inputs. It withholds the total for missing, stale, mismatched, or overallocated reports, even when current use is low. It checks each project share independently, including pilot and extended limits. Only a later intake generation allows a revised project allocation within the combined pool. Live polling and report presentation remain outside this rehearsal. The simulated app uses a separate store to avoid reusing earlier discovery cursors. No files were migrated.
- All eight interruption scenarios passed recovery checks. An isolated SwiftPM executable built the app sources with the local packages. An initial nested sandbox blocked package resolution. The unsigned Debug build then passed with Xcode’s own sandbox, local packages, automatic package resolution disabled, and package updates skipped. Interactive UI validation was not performed.

The review found that equal additional 64 MiB campaign shares could block the QRSSMac maximum plus 49 smaller 320 KiB submissions and receipt traffic. The [proposed limits](phase-7-authorization.md) now divide the additional 128 MiB into 52 and 76 MiB. F1 liabilities remain charged. A limit of 60 new grants per deployment cannot supply 100 independent authorization samples per deployment. Record incomplete coverage unless a revised matrix receives separate approval.

## Stopping point

The provisional 200 and 250 MiB project allocations leave 50 MiB unavailable. The synthetic account floor is 1 GiB. Verify actual capacity, unrelated usage, and each account's workload including APT before relying on these assumptions. The mock writer boundary does not prove isolation for a shared Dropbox registration. A partially completed transfer of capacity requires reconciliation with both participants paused. No live redistribution, account changes, provider tests, cleanup, or deployment occurred. Follow the [authorization gates](phase-7-authorization.md) before external work.

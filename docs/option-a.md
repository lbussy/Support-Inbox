# Option A · Local qualification report

**15 December 2026 · Gate B only.** The [current plan](implementation-plan.md) and [ADR-019](decisions/ADR-019.md) replace the [Phase 7.3 single-ledger rehearsal](phase-7-worker.md) for future work. Each project runs the same code with a distinct identity and allocation. All results below use synthetic input and local storage. Public intake remains disabled.

The [ADR-022](decisions/ADR-022.md) rerun used Worker source SHA-256 `70a28b161fcbf966ee6b873288be71f5da83301edc99167aa490c6b9df28e162`. The historical digests below describe older layouts. The new pilot reproduced the same counts. No stored pairs, credentials, or cursors were migrated.

## App Folder review

Both simulated registrations accept the same relative API directories. Each project has separate reader and writer credentials. The synthetic provider checks the grant against the expected namespace, isolates objects by namespace and path, and verifies session ownership. Control tests stored different bytes at an identical path in both projects, checked independent metadata, and rejected swapped grants and a foreign session. These direct provider controls run outside the pilot totals.

Swift, Node, and Python check the same WsprryPi intake [namespace vector](../Contracts/Common/declaration.md#local-binding-version-2). The initial Swift run exposed a foreign receipt advancing a cursor after both projects adopted identical roots. Discovery now rejects foreign file prefixes before saving a page. Regression tests also cover changed registrations, mismatched OAuth clients and accounts, identical roots, and restart with a stale destination. The ledger preserves outstanding charges when the namespace is absent or incorrect. The final review added namespace binding to admission proofs and verified rejection even under the same signing key. A rejected change page now blocks stale evidence through restart and retries from the prior cursor.

## Reproduction and limits

Use the [offline launchers](../Services/Cloudflare/README.md) with Node 26.15.0 and pinned workerd 1.20261203.1. The [generator](../Services/Cloudflare/tests/build.mjs) hashes the compatibility setting for 2026-11-01 and the ordered paths and byte digests of worker, provider, coordinator, ledger, partition, and contract. The original source SHA-256 was `7bbf0097b98898e8c35b49fb3a083a9cb2ec132331eb12c2daf230db8336fd7b`. Both offline trials were repeated with `/Project Support/` and source SHA-256 `6cb3cd3e026778818a279c471a14028c2033ae4b41156779d045dc30b07b7f9a`. Counts below were unchanged. The two-project rehearsal remains offline only. The digest excludes disposable identities, test bindings, and the synthetic provider service. Allow space for roughly 147 MiB of observed workerd scratch plus margin. The launchers remove their private temporary trees.

Two private services have independent SQLite namespaces and disposable credentials. Their common storage double checks session and project ownership. A separate reader verifies metadata and content. Controls exercised simultaneous 320 KiB uploads, cross-project access, operator authorization, expiry, replay, renewal, cancellation, uncertain completion, quarantine, and signature tampering. A fresh pilot used 256 KiB units.

| Pilot project | Ciphertext sizes | Units | Driver calls | Submitted bytes including both receipt passes |
|---|---|---:|---:|---:|
| WsprryPi | 64 KiB and 25 MiB | 101 | 112 | 26,282,598 |
| QRSSMac | 50 MiB | 200 | 207 | 52,430,006 |

Committed storage totaled 78,710,670 bytes including one copy of each receipt. Driver calls include two denied operator requests. These local counts cannot establish provider billing, remote storage behavior, or Cloudflare CPU compliance.

## Regression and assessment

- All 41 Node tests passed, including rejection of a previous destination without releasing its charge. The [partition tests](../Services/Cloudflare/tests/partition.test.mjs) exercise independent grants, receipt-inclusive ceilings, headroom, reallocation, and stale handles. All 24 size trials matched the expected unit and charge counts across 2,258 units.
- The offline contract run passed 11 tests with three encrypted synthetic pairs covering WsprryPi browser and SSH receipts and the QRSSMac manifest. It included 121 differential checks and 57 unsafe archive rejections. The preserved qualification sources and both producer checkouts remain unchanged.
- DropboxIntegration passed 21 tests per configuration with all networking denied. The [localhost-only run](testing.md#explicit-localhost-callback-check) passed all 22 tests in Debug and Release, including synthetic IPv4 and IPv6 returns. The [Mac report](../Packages/DropboxIntegration/Sources/DropboxIntegration/Capacity.swift) requires already authenticated inputs. It withholds the total for missing, stale, mismatched, or overallocated reports, even when current use is low. It checks each project share independently, including pilot and extended limits. Only a later intake generation allows a revised project allocation within the combined pool. Live polling and report presentation remain outside this rehearsal. The simulated app uses a separate store to avoid reusing earlier discovery cursors. No files were migrated.
- All eight interruption scenarios passed recovery checks. An initial nested sandbox blocked package resolution. The unsigned Debug build then passed with Xcode’s own sandbox, local packages, automatic package resolution disabled, and package updates skipped. Interactive UI validation was not performed.

The review found that equal additional 64 MiB campaign shares could block the QRSSMac maximum plus 49 smaller 320 KiB submissions and receipt traffic. The [proposed limits](phase-7-authorization.md) now divide the additional 128 MiB into 52 and 76 MiB. F1 liabilities remain charged. A limit of 60 new grants per deployment cannot supply 100 independent authorization samples per deployment. Record incomplete coverage unless a revised matrix receives separate approval.

## Stopping point

The provisional 200 and 250 MiB project allocations leave 50 MiB unavailable. The synthetic account floor is 1 GiB. Verify actual capacity, unrelated usage, and each account's workload including APT before relying on these assumptions. Offline checks cannot establish real Dropbox isolation, concurrent grant behavior, signed Keychain persistence, or an approved source of account capacity evidence. See [Gate D](phase-7-authorization.md#phase-744-app-folder-transition) for subsequent live grant evidence. A partially completed transfer of capacity requires reconciliation with both participants paused. The offline rehearsal made no external changes. Follow the [authorization gates](phase-7-authorization.md) before external work.

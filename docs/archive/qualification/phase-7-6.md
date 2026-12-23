# Phase 7.6 · WsprryPi direct uploads

For Phase 7.6, restore the original issue-specific WsprryPi temporary upload links for controlled beta use only. The Worker limits link issuance. It cannot enforce uploaded byte counts before storage. Unrestricted public intake remains disabled. The previous session pilot stopped before transfer and its authorization does not carry over.

## One deployable artifact

See the [direct issuer and configuration](../../../Services/Cloudflare/README.md#phase-76-controlled-beta). No session admission or chunk forwarding is involved. Synthetic 64 KiB and 25 MiB pairs passed offline with mock Dropbox content hashes.

The WsprryPi reader also pairs flat `/Incoming/<issue>-<uuid>.tar.gz.age` and .receipt.json siblings by their common stem. The qualification root is /_Qualification/Incoming/. The UUID identifies a pair, not the receipt artifact. These pairs lack an authenticated declaration and remain for manual review. All local size and integrity checks still apply.

## Live execution

**Passed on 16 December 2026 UTC.** The WsprryPi Worker at `support.wsprrypi.net` issued temporary links for synthetic issue 123 under bearer-protected qualification mode. The test driver posted directly to Dropbox. Separate short-lived writer and reader grants identified the same account and qualification folder.

| Encrypted bundle | Receipt | Independent revision-bound readback |
|---|---:|---|
| 65,536 bytes | 673 bytes | Both files matched |
| 26,214,400 bytes | 679 bytes | Both files matched |

Dropbox returned the expected content hash for each POST. The reader checked the common filename stem, size, Dropbox content hash, ordinary SHA-256, and exact bytes against each local original. The four objects totalled 26,281,288 bytes in `/_Qualification/Incoming/` before [Gate I cleanup](phase-7-authorization.md#phase-78-cleanup). Local test copies were removed.

The first attempt stopped before transfer. A subsequent attempt verified the canary before the next link request returned HTTP 403 with `Closed`. The final attempt confirmed the existing pair by hash and resumed only the large transfer. Two more explicit closed responses preceded successful issuance. The cause of the intermittent denials was not established. An authenticated probe of an unconfigured issue returned `Issue closed` once the protected handler answered. That signal did not guarantee readiness on every subsequent request. Retry only explicit pre-issuance denials within a bounded window. Reconcile ambiguous writes before any resend.

Shutdown restored disabled mode. Cloudflare retained secret bindings when omitted from the deployment, so the operator explicitly removed ACCESS and WRITER and verified the resulting configuration. Unauthenticated requests returned 403. All temporary Dropbox grants and the temporary Cloudflare account token were revoked. No paid service or public intake was enabled.

This verifies direct transport on Free across multiple attempts. Worker CPU percentiles, sustained performance, pre-storage byte enforcement, live Mac ingestion, decryption, and acceptance were outside this result. No beta cutover occurred. Phase 7.7 remains cancelled. Phase 7.8 cleanup is complete.

## Historical session pilot

The following results and proposed follow-ups describe the superseded session path only.

## Evidence and remaining work

The network-denied [launcher](../../../Services/Cloudflare/test-pilot.sh) bundled once with Wrangler and ran the same artifact with SQLite and simulated Dropbox. The two qualification cases completed in 110 driver requests, including 101 units and six separate reader calls outside the Worker count. Corrupting the first readback prevented the second admission. An independent offline intake test used an anonymous receipt, rejected a qualification proof, verified the distinct intake path and readback, and checked shutdown. It caught and verified the correction of an incorrect provider root selection.

## Live result · 16 December 2026 UTC

Verified the active WsprryPi zone and Workers Free in Firefox. Confirmed the candidate hostname was unused. Staged the new Worker with SQLite and no ingress. The first staging check compared a returned subdomain object with the smaller request object and stopped before uploading code. After owner-approved credential rotation, verified no prior versions, routes, or objects and resumed on the same Worker. The deployed bundle SHA-256 was `fcece3257cb5b6c27c3b98635d5e60de2b780f6d4e76cbcc7253d5112b593b49`. Connected only `support.wsprrypi.net`. Unauthenticated HTTPS checks returned 403.

The owner approved a 512 MiB reserve for combined outstanding beta exposure and unrelated growth. Separate temporary PKCE grants had exact reader and writer scopes, matched account and folder identities, and confirmed an empty qualification directory. No diagnostic content was read. No files were uploaded.

The live event monitor counted 42 events with reported CPU of 0–1 ms before qualification configuration. Only a few denial probes were planned. The staging operator checked outcome and CPU but failed to enforce the unexpected-event stop before applying the qualification configuration. Restored disabled settings on observing the discrepancy, before starting the driver. The source of the other events is unknown. No evidence established an accepted submission. Cloudflare returned zero persisted objects in the new namespace. Verified the disabled deployment, absence of active secret bindings, disabled workers.dev access, and HTTP 403 with no-store for the former operator credential. Both Dropbox revocations and monitor closure returned HTTP 200. Removed the temporary Cloudflare token and verified absence. The disabled custom domain remains reachable and rejected requests can consume quota.

The owner approved revised monitoring and one resumed attempt under the existing limits. Require fresh grants, headroom, and capacity evidence. Neither the canary nor the large transfer, readback, or upload CPU was tested live. The signed local v2 envelope remains a candidate under [ADR-011](../../decisions/ADR-011.md). Public issuer integration and automatic provider credential renewal are outside this test.

## Resumed attempt · 16 December 2026 UTC

The [monitor](../../../Services/Cloudflare/pilot/monitor.mjs) reserves driver operations before dispatch, correlates trace events by random per-request markers, charges unrelated edge denials to the same ceiling, and stops on unexpected successes, unexpected object dispatch, failed driver operations, telemetry gaps at checkpoints, or a resource breach. No raw traces are retained. Use the same monitor throughout the run, including the preflight denial. The driver’s first readiness check is an intentional rejection. Remaining driver calls require success. The monitor cannot prevent unsolicited requests from reaching the hostname.

The local bundle matched the deployed digest. Verified the disabled configuration and empty namespace, fresh separate Dropbox grants, matching account and folder IDs, an empty test directory, and current capacity with the 512 MiB allowance. The preflight 403 was accounted for with no missing events. The driver received the expected 403 and then 200 for readiness. Reader metadata returned 200. The canary admission request returned 403 before any transfer unit. The operator stop also returned 403, so the stop latch is unconfirmed. The management plane restored disabled configuration, verified the active version and absence of secret bindings, and immediately reported zero persisted objects. This listing alone cannot prove that no transient admission occurred. Both Dropbox revocations and live monitor closure were confirmed. The staging credential was removed from Cloudflare. No retries or artifact transfers occurred.

The five Worker requests included the preflight probe. The failed operation was a driver request, not a background count. The uniform denial response cannot distinguish a stale deployment from an authorization, framing, capacity, provider, or ledger rejection. Before a new attempt, reconcile the ledger, correlate deployed versions with operation results, and add sanitized failure-stage reporting. Preserve the existing limits. The five offline monitoring checks include 42 unrelated denials, a failed admission, and shutdown handling. Both synthetic sizes passed locally only.

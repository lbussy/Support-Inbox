# Q810 revision 16 · Evidence for issue and PIN qualification

**Prepared offline only.** Fresh owner approval and an explicit start are required for one coordinated C, E, and F campaign in the dedicated WsprryPi session. No production activation. Follow [R15](phase-8-1-10-qualification-r15.md) and its inherited procedures except where superseded below. No previous authorization, receipt, ledger, credential, or supervisor carries forward.

## R15 closure evidence

The December 21, 2026 run started at 11:03:33 UTC. Gate C passed. Gate E verified the original Workers, 25 historical modules, namespace, and prior state. The authenticated probe succeeded after four negative controls. The telemetry query returned HTTP 200 and four events. The Worker check at `pair.type` failed before CPU acceptance. The retained report cannot distinguish an unexpected layer count from different provider type labels. No raw provider records were retained for replay. Gate F did not run.

The emergency stop was acknowledged, both OFF versions and disabled routes were verified, independent denial returned 404, and both temporary grants were revoked and verified absent after reload. Production remained on 912b77bb at 100% with unchanged routes. Dashboard counts were 16/31/0/17 for C/E/F/closure. Management counts were 56/0/16 for E/F/closure. Seven ingress requests including denial and one telemetry read were used.

## Telemetry decision

The [shared collector](../../../Development/CloudflareQualification/q810-r16/evidence.mjs) identifies an operation by its exact marker and a successful invocation by its CPU and wall measurements. E and F use the same evidence rules, including stop. Provider type labels and record order have no authority. Each layer must have two distinct records with the same nonblank request ID, whether in metadata or Worker fields. A marker and a complete timing measurement must be attributable to separate records. Reject contradictory IDs, conflicting markers, partial timing, and conflicting measurements. Never choose the lower CPU value. A zero measurement is valid with the inherited 1 ms precision allowance.

Keep the full privacy scan, response and notice validation, four unique events, dataset, account, script, version, execution model, time bounds, and complete unsampled results. Preserve separate Worker and object CPU screens with adjusted maximum below 10 ms, p95 at most 7 ms, and p99 at most 8 ms. These are screening measurements only. Fixed failures distinguish layer count (`pair.count`), marker, request, timing, and CPU margin without printing provider text. A failed check requires containment and closure. Never query again to repair missing evidence.

## Recovery and admission

Use a fresh R16 private directory, one browserWindow and action ledger, R16 prompt titles, and labels `Q810R16-<start-ms>-S` and `Q810R16-<start-ms>-O`. Apply the [Gate C procedure](phase-8-1-10-qualification-r12.md#gate-c), including the masked rehearsal, one separately authorized time.cloudflare.com UDP/123 exchange inside ±1,000 ms, three fixture reads, owner shutdown, inventory, production, retention, exports, and reserves. Apply [immediate grant verification](phase-8-1-10-qualification-r14.md#immediate-grant-verification-for-the-next-build) with the original common expiry. Recover UI faults only within the ledger. Never repeat an uncertain write.

Require the original Screen namespace and binding to si-q810-r2-core, instance Q810-r2, ten requests, zero errors, and 20.48 kB over a range covering all December 20 and 21 activity through admission. Last recorded activity was December 21 at 11:09:53 UTC. Expand a rolling dashboard range if it drops earlier requests. Require the E-only closure evidence above. Bind PRIOR to 10 on the active core and verify it before opening ingress.

| Worker | History | December 21 OFF at 100% UTC | December 21 E UTC |
| --- | ---: | --- | --- |
| si-q810-r2-core | 15 | edfdf489 at 11:10:01 | 8e12dd93 at 11:08:22 |
| si-q810-r2 | 14 | 2a4b670d at 11:09:55 | 1d6f9bf1 at 11:08:26 |

Verify the four new prefixes in order and the R15 account and suffix commitment, all 29 historical modules, full version identities, timestamps, and allocations before writing. Preserve the complete single page of three to ten applications, disabled pair, creation windows, OFF bindings, no secrets, logging off, caller isolation, and no alternate ingress. The latest core pair uses R15 bytes. Ingress bytes are unchanged.

E staging verifies each new module while disabled. At E-clear review the preflight, module checks, shutdown access, remaining reserves, and grants. E-clear releases the final checks. Both deployment histories and binding sets are read back after clearance before enablement, eliminating four duplicate reads. Reject drift before exposure. Retain all controls and isolation checks, propagation and driver delays, authenticated shutdown, independent denial, and explicit E acceptance before F. F and closure checks remain unchanged.

Only the first authenticated E probe can establish the predecessor. Require the exact schema, empty sealed table, and 15 immutable rows comprising the twelve [R15 predecessor rows](phase-8-1-10-qualification-r15.md#admission-and-reuse) plus r15.start 1797851013000, r15.E 1, and r15.Estop 1. Use fresh r16 keys. Never reset, migrate, or probe separately. A changed history or consumed state invalidates this baseline.

## Limits and stopping point

Retain [all R15 ceilings](phase-8-1-10-qualification-r15.md#unchanged-ceilings) including seven-day unused authority expiry, four hours total, deadlines 60/120/210/240 minutes, 80/160/80/96 actions, 4/4/12/4 MiB, management 60/40/50 and dashboard 100/40/46 for E/F/closure. E has zero spare management calls. No transfers, extra queries, or retries. Keep twice-remaining reserves, UTC rollover protection, zero incremental cost, accepted IP and nonsensitive metadata only for seven days, no credentials, PINs, or diagnostics in logs, no Dropbox operations, no real submissions, no production writes, and no Gates I or J.

## Offline reproduction

Run `bash Development/CloudflareQualification/q810-r16/offline.sh` from the checkout. Verify SHA256SUMS digest `5665aeb4d3208dfe31c5d4274f00f49efc23bc2f63c08d02528fcd079cac582b` and every entry. Core SHA-256 is `9dab9e750ef38917751ad7ac1cc22a5f47053fee21403159a6decea6ed903d13`. Copy only the manifest entries and SHA256SUMS to a new 0700 directory. Never execute the mock tree for live work.

Verify the [private R12 source digest and entries](phase-8-1-10-qualification-r12.md#offline-evidence-and-preparation), then copy only groups.json and Q810Input.app into the new directory. Run `python3 adapter.py /private/tmp/Q810-r12-source.Wrx0QU0N/manage11.mjs 5665aeb4d3208dfe31c5d4274f00f49efc23bc2f63c08d02528fcd079cac582b`. Verify manage16.mjs SHA-256 `45f9782c64da788cf7526e47f48a8071ef0d95cbedeac0fd78ca835cd2594baf` and run `node manage16.mjs` without arguments for offline payload validation. Reconstruct and verify missing temporary inputs offline.

Offline coverage includes a synthetic R15 type rejection, 72 valid layouts, 504 conflicting or incomplete variants, 140 admission rejections, eight pre-exposure drift cases, 45 transport faults, 40 local workerd checks, and simulated management counts of 60/28/16. Live record compatibility, current provider state, CPU measurements, and intake qualification remain unverified.

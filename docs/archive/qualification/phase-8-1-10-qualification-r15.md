# Q810 revision 15 · Telemetry evidence and stopped Screen reuse

**Offline only.** Require fresh owner approval and explicit start for one coordinated C, E, F run in the dedicated WsprryPi session. No production activation. No prior authority, supervisor, receipt, ledger, or credential carries forward. Retain [R12 admission and closure](phase-8-1-10-qualification-r12.md), [R13 transport checks](phase-8-1-10-qualification-r13.md#changes), and [R14 browser accounting](phase-8-1-10-qualification-r14.md#required-browser-entry-point-for-the-corrected-build) with the R15 changes below.

## R14 evidence

The corrected December 20 run started at 23:13:23 UTC and closed at 23:26:44 UTC. Both grants and the prior module checks passed. After four negative controls, the authenticated E probe succeeded. Telemetry returned HTTP 200 and failed at query.noticeShape. No CPU evidence was accepted. The emergency stop was acknowledged and independent denial returned 404. Both OFF deployments, modules, and isolation checks passed. Both grants were revoked and verified absent. Production 912b77bb remained at 100% with unchanged routes. No F operations ran.

The shared dashboard ledger recorded C/E/F/closure totals of 16/31/0/17 including the four C reservations. Management used 56/0/16 E/F/closure calls. There were seven ingress requests including denial and one telemetry query.

## Notice validation

A synthetic message-only notice reproduces query.noticeShape under R14. That check also covered the count, record type, fields, code, text length, and type. Provider text was deliberately discarded. The exact live trigger is unknown.

[The R15 validator](../../../Development/CloudflareQualification/q810-r15/notices.mjs) accepts absent, null, or empty messages and up to eight records with nonblank message text of at most 256 characters. A code is optional. When present it must be a nonnegative safe integer in canonical JSON notation. Optional type must be info. Accept message-only notices without requiring particular wording or a language. Explicit warning indicators remain a conservative veto. Text alone cannot establish completeness. Free-form warnings in other languages may escape the text check, and benign mentions of warning terms may stop the run.

[The collector and tests](../../../Development/CloudflareQualification/q810-r15/derive.py) retain strict response, duplicate-key, raw number, privacy, explicit success, and empty-error checks. Require a completed non-dry same-account run without sampling, truncation, or pagination. Require four matched events, unique IDs, exact version, dataset, execution model, request timing, markers, and independent Worker and object CPU checks. A message never supplies missing evidence. Preserve the inherited CPU thresholds and screening limitations. On a notice failure report only a fixed query.notice suffix identifying Count, Record, Fields, Code, Type, Message, Size, Privacy, or Warning and the inherited bounded context. Never log provider text, credentials, PINs, or diagnostic content.

## Admission and reuse

Use one freshly verified private R15 directory, supervisor, and browserWindow instance. Use R15 prompt titles and one-time `Q810R15-<start-ms>-S` and `-O` grant labels. Apply the [Gate C procedure](phase-8-1-10-qualification-r12.md#gate-c), including masked rehearsal, one separately approved time.cloudflare.com UDP/123 exchange with the entire interval inside ±1,000 ms, three public fixture reads, owner shutdown, clean token inventory, retention and export checks, and a fresh production comparison. Verify twice the remaining workload and production headroom under the [UTC rollover rules](phase-8-1-10-qualification-r11.md#utc-rollover-procedure). Recover from UI rendering faults within the ledger using visible scoped evidence. Stop on safety failure. Never replay an uncertain write.

Require the original namespace, bound si-q810-r2-core, instance Q810-r2, eight requests, zero errors, and 20.48 kB over a range covering all December 20 activity. Last observed activity was 23:24:47 UTC. A new day's zero does not qualify. Require the earlier E-only and closure evidence. Bind PRIOR to 8 on the active core only and verify readback.

Apply [immediate verification](phase-8-1-10-qualification-r14.md#immediate-grant-verification-for-the-next-build) to both grants. Use each role's current-minute start and the original common expiry. Review exact timestamps and scope. The form freshness cutoff never schedules a wait. Verify once immediately after each private transfer. Use ui.issue for the single click and paired handoff. Reconcile both names. Refusal or uncertainty requires closure.

Before any Worker write, require a single complete three-to-ten-row inventory, original creation windows, exact disabled pair, no extra ingress, no secrets, logging off, correct OFF bindings, and caller isolation. Verify all 25 historical module digests, full version IDs, time windows, and single 100% allocations. Compare the account and ordered prefixes to `040b7c75da838d9ab9729d3384729d7c38a9e1552026d1c7b296204247b03173`.

| Worker | Total | Newest OFF on December 20 UTC | Previous E | Older records |
| --- | ---: | --- | --- | --- |
| si-q810-r2-core | 13 | 47e4600b at 23:24:53 | 7a349459 at 23:23:12 | Eleven R14 baseline records |
| si-q810-r2 | 12 | 074046c8 at 23:24:48 | 99e23bbc at 23:23:17 | Ten R14 baseline records |

The newest core pairs use R14, R13, R11/R12, and R10 bytes in order, followed by five original versions. Ingress bytes are unchanged. Keep the three-second guarded post-deployment delay, one module read per version, and ten-second guarded pre-driver delay.

In E, the core pre-POST inspection verifies private logging immediately after the logging change. Each deployment still checks history, bindings, and bytes while disabled. E-clear releases the final checks. The two post-stage controls checks run together with the pre-enable checks after clearance. The final disabled ingress inspection also verifies identity immediately before the enable PATCH. Verify both Workers again after enablement and disablement. No extra requests, retries, or reallocation. F and closure retain their full checks.

Only the first authenticated E probe may establish the predecessor. Require the exact prior schema, empty sealed table, and exactly twelve immutable rows. Require start 1797784723000, r7.start 1797792113000, r13.start 1797803204000, and r14.start 1797808403000, each with E and Estop equal to one under its prefix. Reject missing, extra, stale, or consumed state before creating r15 counters. No exploratory call, reset, migration, or alternate layout. Stop on failure, contain independently, verify denial and grant absence, and compare production. Require E measurements, authenticated stop, denial, and explicit evidence acceptance before F. A changed deployment invalidates this baseline.

## Unchanged ceilings

Keep the [R12 allocations](phase-8-1-10-qualification-r12.md#limits-and-authorization-boundary) and all inherited individual limits. Seven-day unused authority expiry, four hours total, deadlines 60/120/210/240 minutes, actions 80/160/80/96, and 4/4/12/4 MiB for C/E/F/closure. E/F/closure retain 60/40/50 management and 100/40/46 dashboard slots. All four extra historical module reads are offset by the combined checks described above. No spare E management calls remain. No transfer between phases. Twice-remaining reserves, production headroom on both UTC dates, and zero incremental spend.

Seven E controls and independent denial within ten probes and two telemetry reads. Keep 25 F operations plus stop within 100 requests, ten GitHub reads, 26 F telemetry reads, 29 private invocation pairs, and 116 expected events. Five active PINs, one issue grant, five PIN grants, twelve simulated links, and 1 MiB logical state. Only previously accepted IP and nonsensitive metadata in private logs for seven days. No historical queries, Dropbox operations, real submissions, paid changes, production writes, Gate I, or Gate J.

## Reproducible offline preparation

Run `bash Development/CloudflareQualification/q810-r15/offline.sh` from the checkout. Verify SHA256SUMS against `20258833042af079862229611d41006b3906930791279924d5fc0936545497c4` and verify every entry. R15 core SHA-256 is `74fee472d33358f4228f1858f473d64dbe915b0c3574e50a0a27280b6f451b8a`. Copy only manifest-listed files and SHA256SUMS to a fresh 0700 directory. Never run the synthetic mock tree.

Verify the [R12 private source digest and entries](phase-8-1-10-qualification-r12.md#offline-evidence-and-preparation) and copy only groups.json and Q810Input.app. In the private directory run `python3 adapter.py /private/tmp/Q810-r12-source.Wrx0QU0N/manage11.mjs 20258833042af079862229611d41006b3906930791279924d5fc0936545497c4`. Require manage15.mjs SHA-256 `b9ef6818825616d2ded0f2e50b65ce04c20752ad6ed936c0707a4c7ed79ae55f`. Run `node manage15.mjs` without arguments for offline payload validation. Private inputs are temporary. Restore and reverify missing inputs offline before a restart.

Offline validation covers the R14 rejection replay, both grant roles, 124 admission rejections, six pre-exposure drift cases, 45 transport faults, 40 local workerd checks, and simulated E/F/closure management usage of 60/28/16. Live notice compatibility, immediate grant acceptance, current deployment and SQLite state, and CPU measurements remain unverified.

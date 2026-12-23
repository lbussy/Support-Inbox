# Q810 revision 13 · Transport diagnosis and Screen reuse

**Offline preparation only.** The prior window is closed. Require fresh approval and explicit start for one coordinated C, E, F window. No production activation. Inherit the [R12 procedure and limits](phase-8-1-10-qualification-r12.md), with the following replacements. Use the generated R13 modules, R13 prompt titles, and one-time `Q810R13-<start-ms>-S` and `-O` labels throughout. Never execute an earlier supervisor or reuse a receipt, secret, or ledger.

## R12 finding

The driver entered E at 21:38:47.010 UTC on December 20. Closure began 362 ms later. The first two negative controls and the authenticated probe share the operation name probe. The driver set control.transport before dispatch and advanced the marker only after reading and rebuilding the response. It recorded neither an HTTP status nor the exact control. An unacknowledged emergency stop does not establish whether the object was touched. The independent 404 verified denial after disablement only.

[Offline reproduction](../../../Development/CloudflareQualification/q810-r13/transport.test.mjs) produced the same R12 result for a large 404 page, name resolution failure, broken body stream, and oversized denial. The short interval makes a full 12-second timeout unlikely. Route propagation is plausible. No retained evidence identifies the live cause.

## Changes

- After enabling and verifying the temporary ingress, [allow ten seconds](../../../Development/CloudflareQualification/q810-r13/settle.mjs) for propagation before the existing sequence in each phase. This allowance uses the original deadline and public exposure window. Check the halt signal and phase deadline every second. No warmup, polling requests, additional probes, or retries. No delay on the emergency stop path.
- The [operator](../../../Development/CloudflareQualification/q810-r13/operator.mjs) records status before consuming a body. Cancel unexpected statuses and redirects, preserve the 2,048-byte response ceiling, manual redirect policy, and 12-second timeout. Require the original exact denial and success responses. Never accept an edge error as a protected denial.
- The [failure reporter](../../../Development/CloudflareQualification/q810-r13/failure.mjs) distinguishes the E control ordinal and action, guard, DNS, TLS, timeout, socket, other connection, redirect, HTTP, body read, size, and reconstruction failures. Preserve the primary reason and separate emergency transport outcome. Elapsed milliseconds and buffered bytes are bounded. HTTP status is present only when available. Only the supervisor's acknowledgement proves a successful stop. Never log exception strings, response bodies, credentials, PINs, or diagnostic data.

## Admission and recovery

Apply [Gate C](phase-8-1-10-qualification-r12.md#gate-c) including one separately authorized time.cloudflare.com UDP/123 exchange, the one-second interval bound, three issue reads, independent owner shutdown, full account reconciliation, masked rehearsal, production comparison, and rollover reserve. Use a fresh covering interval including the original December 20 activity and the interrupted R12 window. A daily zero cannot substitute. Recover from rendering or navigation faults inside the ledger using visible scoped evidence, including the accessible instance row. Stop on contradictory or missing safety evidence. No uncertain-write replay.

Use the same pinned namespace, core association, and Q810-r2 instance. Require zero errors and 20.48 kB. The [Gate C reader](../../../Development/CloudflareQualification/q810-r13/gate.mjs) accepts only the following request counts. priorClosure means verified management containment, grant revocation, and independent denial. It does not assert a successful object stop. Supply the actual request count in screen.requests. The generated supervisor binds this number as PRIOR on the active core only and verifies its readback.

| Covering requests | Required immutable predecessor on the first authenticated E probe |
| ---: | --- |
| 4 | Exactly the six R10 rows with original start 1797784723000, r7.start 1797792113000, and both E and Estop pairs equal to one. No R12 rows. |
| 6 | Those six rows plus exactly r11.start 1797802150000, r11.E 1, and r11.Estop 1. R12 used r11 keys. |

The [object verifier](../../../Development/CloudflareQualification/q810-r13/predecessor.mjs) checks the selected layout before creating fresh r13 counters. Require the exact prior schema, empty sealed table, no extra keys, and at most 1 MiB. Any incomplete, mismatched, unknown, or already consumed state blocks qualification. A denied probe is not proof of any specific state. No reset, migration, retrospective stop, separate discovery probe, or alternate layout retry. Preserve earlier charges.

Use the [R12 paired handoff procedure](phase-8-1-10-qualification-r12.md#r12-private-handoff-for-both-roles) with the generated R13 reader and explicit E ledger. Verify both grants and one complete API inventory of three to ten rows. Keep production outside the writable pair. Require the original creation windows, namespace binding, caller isolation, OFF bindings, no secrets or exposure, logging off, and the following histories before staging. Verify every full version UUID against the module, original deployment window, and 100% allocation. Compare the ordered eight-character prefixes and account against the new history commitment.

| Target | Total | Newest OFF and previous E on December 20 UTC | Earlier records |
| --- | ---: | --- | --- |
| si-q810-r2-core | 9 | 21:38:49 and 21:38:10 | Seven R12 baseline records |
| si-q810-r2 | 8 | 21:38:48 and 21:38:11 | Six R12 baseline records |

The newest two historical core modules use the R11 digest, the next two use R10, and the oldest five retain the original digest. Ingress is unchanged. Preserve the stage, enablement, denial, measurement, CPU, acceptance, and independent closure gates. Require measured E success and denial before F. On failure stop, contain, revoke all attempted grants, verify absence and production, and record usage and new histories. A changed deployment invalidates this baseline.

## Unchanged ceilings

Keep the [R12 allocations](phase-8-1-10-qualification-r12.md#limits-and-authorization-boundary) and all inherited individual limits. Seven-day unused authority expiry, four hours total, deadlines 60/120/210/240 minutes, actions 80/160/80/96, and 4/4/12/4 MiB for C/E/F/closure. E/F/closure retain 60/40/50 management and 100/40/46 dashboard slots. Four additional historical module reads consume existing E headroom. No transfer between phases. Twice-remaining reserves, production headroom on both UTC dates, and zero incremental spend.

Seven E controls and independent denial within ten probes and two telemetry reads. Keep 25 F operations plus stop within 100 requests, ten GitHub reads, 26 F telemetry reads, 29 private invocation pairs, and 116 expected events. Five active PINs, one issue grant, five PIN grants, twelve simulated links, and 1 MiB logical state. Only previously accepted IP and nonsensitive metadata in private logs for seven days. No historical queries, Dropbox operations, real submissions, paid changes, production writes, Gate I, or Gate J.

## Reproducible offline preparation

Run `bash Development/CloudflareQualification/q810-r13/offline.sh` from the checkout. Verify SHA256SUMS against `eb1dafc79393ca34a8e553059e47e01f48f2966c37d2e889af7345564b0f7576` and verify every entry. R13 core SHA-256 is `2b8fa369e858359919847164d5932d0caa08a4bcd11ef0c782cb24e986699b5c`. Copy only manifest-listed files and SHA256SUMS to a fresh 0700 directory. Never run the synthetic mock tree.

Verify the [R12 private source digest and entries](phase-8-1-10-qualification-r12.md#offline-evidence-and-preparation) and copy only groups.json and Q810Input.app. In the private directory run `python3 adapter.py /private/tmp/Q810-r12-source.Wrx0QU0N/manage11.mjs eb1dafc79393ca34a8e553059e47e01f48f2966c37d2e889af7345564b0f7576`. Require manage13.mjs SHA-256 `a3255d1a89728ddf5c3fb5628d336f71859fd1f8cfb027af33a957e98be8ca2f`. Run `node manage13.mjs` without arguments for offline payload validation. Private inputs are temporary. Restore and reverify missing inputs offline before a restart.

Two network-denied builds matched. Both prior count simulations completed E/F and closure using 58/28/16 management calls. Tests include 95 rejection cases, 45 transport faults, 36 local workerd checks, the existing telemetry and paired handoff regressions, and clean private assembly. The live failure cause, propagation timing, current deployment state, SQLite contents, and measurements remain unconfirmed.

## R13 closeout

December 20, 2026, 21:46:44 to 21:59:10 UTC. C and both grants passed. The four-request predecessor passed the authenticated E probe after four negative controls. Telemetry returned HTTP 200 with success and nonempty messages. No CPU evidence accepted. F never started. Emergency stop acknowledged, independent denial 404. Screen showed six requests, zero errors and 20.48 kB.

Both OFF allocations, bindings and containment verified. Core OFF module read failed with HTTP 404 code 10071. Digest remains unverified. Both grants revoked and verified absent. Production 912b77bb at 100% and routes unchanged. C/E/F/closure dashboard ledger totals were 16/33/0/18 including the four C clock and fixture actions. Management E/F/closure used 54/0/14, with seven ingress requests and one telemetry read. [R14](phase-8-1-10-qualification-r14.md) replaces this baseline. No authority carries forward.

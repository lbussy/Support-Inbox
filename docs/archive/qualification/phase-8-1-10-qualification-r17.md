# Q810 revision 17 · Preserve functional results across telemetry failures

**Offline preparation only.** Require fresh owner approval and explicit start for one C, E, and F campaign in the dedicated WsprryPi session. No deployment, live request, cleanup action, or production change is authorized by this document. Follow [R16](phase-8-1-10-qualification-r16.md) and inherited procedures except for the changes below. Never reuse earlier authority, private directories, grants, ledgers, receipts, or supervisors.

## R16 evidence and stopping point

December 21, 2026 UTC, 11:45:19 through 11:55:32. Gate C passed. Gate E passed with adjusted probe Worker/object CPU of 1/4 ms and stop CPU of 1/2 ms. Independent denial returned 404. Gate F verified malformed input (400) and closed issue (403). The HTTP 200 control envelope carried the application status. The first operation passed telemetry. The second query reported three events and failed at `query.count` before checking their contents. The report cannot establish whether a marker and timing were combined or evidence was missing. No CPU pass is claimed for that operation. No later intake operations ran.

Emergency shutdown was acknowledged. Independent denial returned 404. Both OFF deployments and disabled routes were verified. Both grants were revoked and verified absent after reload. Production remained at 100% on 912b77bb with unchanged routes. Dashboard actions were 17/31/0/17 for C/E/F/closure. Management calls were 60/24/16 for E/F/closure. Screen showed 15 requests, zero errors, and 20.48 kB. The displayed last activity of 11:52:46 preceded the shutdown acknowledgement. Treat it as a dashboard observation only. Exact SQLite state remains an inference until the next authenticated probe.

## Evidence rules

The [driver changes](../../../Development/CloudflareQualification/q810-r17/derive.py) journal a [fixed functional result](../../../Development/CloudflareQualification/q810-r17/results.mjs) in the private run log immediately after validating the complete driver response and before waiting for telemetry. The application code comes from the checked operation plan. Reject duplicate keys, lossy numeric encodings, missing or unexpected fields, invalid counters, and unexpected outcomes. Never journal raw responses. A pending record confirms only functional success. A matching passed record confirms the CPU screen. The failure report counts verified functional and measured steps separately, including a scheduled stop if checked. Emergency shutdown is reported separately. Keep the last pending result on failure. Never replay it, infer a CPU pass, accept a partial gate, or skip a step on a new campaign.

One complete query can contain two, three, or four distinct records. The reported count, array length, and any total must agree. Require one or two records per layer. A single record must independently establish the exact operation marker, request identity, successful outcome, CPU, and wall time. With two records, retain R16 correlation, separate roles, and conflict rejection. Retain privacy, unique IDs, time bounds, dataset, account, version, sampling, continuation, and numeric checks. Reject missing evidence, report the failed layer and check where known, and contain immediately. Keep the R16 CPU margins, single query per scheduled measurement, and 65-second collection interval. Never poll, retry, or backfill.

## Admission and reuse

Use one fresh R17 directory, supervisor, browserWindow, frozen start, and charge ledger. Use R17 prompt titles and one-time labels `Q810R17-<start-ms>-S` and `Q810R17-<start-ms>-O`. Apply [Gate C](phase-8-1-10-qualification-r12.md#gate-c), including the synthetic masked rehearsal, separately approved single time.cloudflare.com UDP/123 exchange within ±1,000 ms, three public fixture reads, clean grant inventory, owner shutdown, and production comparison. Apply [immediate grant verification](phase-8-1-10-qualification-r14.md#immediate-grant-verification-for-the-next-build). Recover dashboard rendering failures within the ledger. Stop on safety failure or uncertain write.

Verify the original Screen namespace, core binding, and Q810-r2 instance over a range covering December 20 and 21 activity through admission. Require 15 requests, zero errors, and 20.48 kB. Use `priorClosedStop:true` only with the R16 evidence above and `priorClosure:true`. The old E-only assertion is obsolete. Set active core PRIOR to 15 and verify readback. Only the first authenticated E probe may establish the predecessor. Require the original schema, empty sealed table, the 15 [previous rows](phase-8-1-10-qualification-r16.md#recovery-and-admission), and exactly these six additional rows.

| Key | Expected value |
| --- | ---: |
| r16.start | 1797853519000 |
| r16.E | 1 |
| r16.Estop | 1 |
| r16.F | 2 |
| r16.Fstop | 1 |
| r16.reads | 1 |

Reject any other state. Use fresh r17 counters. Never reset, migrate, make an exploratory request, or continue from operation three.

| Worker | Prior deployments | OFF at 100% | F | E |
| --- | ---: | --- | --- | --- |
| si-q810-r2-core | 18 | 2920a9e4 at 11:53:58 | 894beb1f at 11:51:14 | 3448bdb3 at 11:48:20 |
| si-q810-r2 | 17 | b2e9f220 at 11:53:53 | a2dd87b4 at 11:51:19 | 95d359a3 at 11:48:25 |

Times are December 21, 2026 UTC. Keep the single complete three-to-ten-application inventory. Request 25 rows per deployment history so the final 21 core and 20 ingress deployments fit. Require exact counts, ordered prefix commitments, unique version IDs, original time windows, and sole 100% allocations. Stop on truncation or drift. Keep both Workers OFF, isolated, and free of secrets and alternate ingress at admission.

Before any write, check all 35 deployment identities and the newest 15 core and 14 ingress module digests, including all six new versions. R16 already verified the oldest three inactive versions of each Worker. Pin their IDs at E preflight and recheck their six module digests under F authority before any F deployment. Reject a mismatch and close immediately. This changes the timing of those six reads. Active code, staged bytes, bindings, isolation, and pre-enable checks remain mandatory. Preserve independent denial, explicit acceptance, and the separate closure reserve. A changed deployment or object invalidates this baseline.

## Limits

Keep [all R16 ceilings](phase-8-1-10-qualification-r16.md#limits-and-stopping-point) and [individual budgets](phase-8-1-10-qualification-r12.md#limits-and-authorization-boundary). Seven-day unused authority expiry, four hours total, 60/120/210/240 minutes, 80/160/80/96 actions, 4/4/12/4 MiB, management 60/40/50, and dashboard 100/40/46 for E/F/closure. No transfers between phases. Require twice-remaining reserves and production headroom across UTC rollover at zero incremental cost.

Keep seven E controls and independent denial within ten probes and two telemetry reads. Keep 25 F operations and stop within 100 requests, ten GitHub reads, 26 F telemetry reads, 29 private invocation pairs, and at most 116 events. Keep five active PINs, one issue grant, five PIN grants, twelve simulated links, and 1 MiB logical state. Only accepted IP and nonsensitive metadata in private logs for seven days. No credentials, PINs, or diagnostic content in logs. No Dropbox operations, real submissions, historical queries, paid changes, production writes, Gate I, or Gate J.

## Offline reproduction

Run `bash Development/CloudflareQualification/q810-r17/offline.sh` from the checkout. Verify SHA256SUMS digest `ccd568c1dc11da39fd0c4d7df4604256e7a38316995819a4365b1769721e6bf6` and every entry. Core SHA-256 is `167500d4aeeb5d04f71da3f55caa5976e5f9fd0177dec4661b319da7cdd3a2e8`. Copy only manifest-listed files and SHA256SUMS into a fresh 0700 directory. Never use the mock tree for execution.

Verify the [private R12 source digest and entries](phase-8-1-10-qualification-r12.md#offline-evidence-and-preparation). Copy only groups.json and Q810Input.app into the new directory. Run `python3 adapter.py /private/tmp/Q810-r12-source.Wrx0QU0N/manage11.mjs ccd568c1dc11da39fd0c4d7df4604256e7a38316995819a4365b1769721e6bf6`. Verify manage17.mjs SHA-256 `9955d769dae2de9ed97ac722acfc5a0ab46f36da4d4e6d6e9611ca1ecc9f10f7` and run `node manage17.mjs` without arguments. Restore and verify missing temporary inputs offline.

The offline suite covers synthetic R16 count rejection, merged evidence, incomplete evidence at every F step, duplicate and rounded control values, 155 admission rejections, six archived digest failures, eight pre-exposure drift cases, 45 transport faults, 44 local workerd checks, and simulated management usage of 60/34/16. E has no spare management calls. The live event shape, deployment page behavior, SQLite state, CPU, and end-to-end intake remain unverified.

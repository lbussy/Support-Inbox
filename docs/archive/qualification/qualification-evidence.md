# Intake qualification evidence

[Research conclusions](wsprrypi-qualification.md) · [Provenance and dependencies](qualification-inventory.md)

## Local comparison · historical candidate q.FvtWLhHl

The local question was whether controlling the stream prevented bad writes and what the whole synthetic workflow cost. These experiments used local mocks. They cannot estimate deployed Worker CPU.

| Variant | Intervention and interpretation |
|---|---|
| A1 | Existing issue issuer and two direct writes. Client and harness check results. No server byte ceiling. |
| A2 | Add eligibility, reservation, receipt binding, and pair metadata checks. Excess storage can occur before rejection. |
| B1 | Native body forwarding. Unknown length can pass excess data. |
| B2 | FixedLengthStream and pipeTo. A late count error cannot recall stored bytes. |
| B3 | Count actual reads, recognize a split age prefix, hash incrementally, and hold the last byte until checks pass. A permissive sink can retain a prefix. |
| B4 | Use the B3 pump into an unnamed session, persist intent, then commit after EOF and digest checks. Reconcile metadata and receipt. Partial sessions remain a liability. |
| B5 | Same session approach without ordinary streaming SHA-256. Postcommit provider size and content hash can agree with a false ordinary digest. |

### Reconstruct the comparison with fresh synthetic data

1. Record source and dependency digests, runtime versions, and configuration. The candidate used Node 26.15.0, Python 3.15.3, age 1.4.0, Miniflare 5.20261203.0-beta, and workerd 2026-12-03 with compatibility date 2026-01-01 and enable_request_signal. Deny outbound network except local harness sockets. Fail teardown on unknown dispatcher destinations. Use isolated disposable ledgers, test identities, mock eligibility, and mock storage with both permissive and strict behavior. Never use a live account.
2. Generate random sample.bin contents with a matching case, v1 manifest, size, and SHA-256 under bundle/ in a gzip TAR. Include issue and private examples. Estimate fixed binary age overhead from encryption of one byte minus 17 bytes. Solve for plaintext length by subtracting that overhead and 16 bytes per started 64 KiB plaintext chunk from the target ciphertext size. The generator iterates five times, leaves room for gzip headers and expansion, pads the gzip stream with zeros inside encryption, and asserts the exact encrypted length. Use fresh randomness. Emit both receipt serializations and validate through the Python inspector. Compare byte-for-byte against producer output separately.
3. Use one client, a fresh runtime per attempt, five rounds, ascending sizes, and cyclic variant order starting at the zero-based round index. Exercise the whole workflow including receipt handling. Independently compare stored bytes, hashes, object count, and residual sessions. Record outcome, round, size, total and per-action wall time, mock calls, bytes, chunk observations, Node process CPU, and memory availability. Separate invocation medians need not sum to the total.
4. Retain failures. Group by variant and size, verify exactly rounds 0–4, and use nearest-rank percentiles. All 175 historical records had outcome `verified` and zero residual sessions. The recorded reassessment reported 62 passes and no failures or skips. No test was rerun during handoff. Five observations cannot establish production tails. Node CPU includes mocks. RSS was unavailable in this run and endpoint readings would miss peaks.

The [sanitized local comparison](local-qualification.csv) retains all 175 observations in run order. Group by variant and ciphertext_bytes, sort total_ms, select the third of five for p50 or fifth for p95, and round only the final value. The three action columns are wall milliseconds for issuance alone in A1, authorization / links / completion in A2, and authorization / upload / completion in B1–B5. Blank actions did not occur. Every recorded action returned HTTP 200. Node CPU is in microseconds. Provider call counts refer to mocks. The export excludes fixture hashes, request paths, and private data.

The following total wall medians in milliseconds were recomputed from the final JSONL, excluding earlier trial files.

| Variant | 64 KiB | 1 MiB | 5 MiB | 10 MiB | 25 MiB |
|---|---:|---:|---:|---:|---:|
| A1 | 8.39 | 9.20 | 12.97 | 17.53 | 32.79 |
| A2 | 18.95 | 19.30 | 21.19 | 27.63 | 43.26 |
| B1 | 22.26 | 47.08 | 150.58 | 274.83 | 669.74 |
| B2 | 20.25 | 47.17 | 151.21 | 276.83 | 670.36 |
| B3 | 22.73 | 81.83 | 303.51 | 580.71 | 1413.85 |
| B4 | 24.57 | 82.97 | 321.18 | 597.56 | 1412.68 |
| B5 | 23.30 | 81.28 | 298.37 | 598.64 | 1383.52 |

At 25 MiB the separate upload medians for B3, B4, and B5 were 1,400.25, 1,399.79, and 1,371.10 ms. The tiny B3/B4 gap cannot resolve commit overhead. Functional probes included 0.5 and 8 Mbit/s pacing on small inputs, slow consumption, invalid and missing lengths, and 1, 2, 4, and 8 clients. Carry these forward alongside the [negative test matrix](wsprrypi-qualification.md).

## Deployed B4 screen · 13 December 2026 UTC

A one-time protected workers.dev exception admitted only two preapproved synthetic fixtures through short-lived credentials. An isolated SQLite Durable Object coordinated transfers. A named private entrypoint in the same deployment delayed first processing by 30 ms, independently counted and hashed the stream, discarded it, and modeled metadata from the allowlist. No real Dropbox, production routes, GitHub, or challenge requests were exercised. This design cannot isolate copying, hashing, and loopback costs.

One client sent authorization receipt, ciphertext, and completion receipt for a 64 KiB canary. Only after telemetry passed did it repeat for 25 MiB. There were no retries. Six HTTP 200 responses accounted for 26,282,820 application body bytes. The sink received 26,281,378 bytes including one receipt per pair. Framing is excluded.

| Operation | 64 KiB CPU / wall ms | 25 MiB CPU / wall ms |
|---|---:|---:|
| Authorize | 3 / 248 | 1 / 84 |
| Upload | 4 / 157 | **234 / 658** |
| Complete | 2 / 115 | 1 / 115 |
| Private sink, higher wall time | 0 / 32 | 124 / 533 |
| Other sink observation | 0 / 30 | 0 / 30 |

Each nine-event window contained three request matches, two sink events, and four ledger events. The latter cannot time seven logical RPCs individually. The report describes path and Ray ID matching. The owner handoff records a subsequent provider requery confirming all six. This review checked the redacted windows offline. The sink rows do not carry matched client IDs. Never add or subtract sink CPU from upload CPU.

**Failed.** The upload used 23.4 times the 10 ms reference. The runner stopped on headroom despite successful synthetic checks. One observation per size yields no meaningful percentiles. Account observations were consistent with Free but lacked a definitive entitlement identifier. Runtime flexibility or unused CPU rollover may be relevant. The specific reason for success is unknown. No invoice was checked.

The log records endpoint disablement, service removal, and inventory reconciliation to one original Worker and one original namespace. The owner subsequently confirmed observability token revocation and Keychain removal, superseding the report’s then-current credential note. No outstanding experimental resources are known. No new account check was performed. The runner is historical source only and must never be replayed under the prior approval.

## Supplementary in-memory comparison

The owner supplied these conversation-only Apple silicon workerd observations. Each 25 MiB configuration used warm-up followed by three batches of twelve transfers. Values are approximate medians of batch-average process CPU milliseconds. No underlying script, raw batch measurements, or runtime controls are established by the final candidate reports.

| Chunk | Controlled stream | SHA-256 alone | Combined |
|---|---:|---:|---:|
| 4 KiB | 60.8 | 15.8 | 79.2 |
| 64 KiB | 29.2 | 9.2 | 37.5 |
| 256 KiB | 26.7 | 8.3 | 35.0 |

Larger reads reduced local cost. Even the best measured controlled stream alone exceeded 10 ms of local process CPU. Moving SHA-256 to the Mac is useful but cannot establish deployed compliance. A future comparison should record process CPU deltas per batch divided by twelve, warm-up, runtime, buffers, and sink behavior separately.

## Capacity assumptions and qualification gates

Historical lab references are [Workers limits](https://developers.cloudflare.com/workers/platform/limits/), [pricing](https://developers.cloudflare.com/workers/platform/pricing/), [logs](https://developers.cloudflare.com/workers/observability/logs/workers-logs/), and [Durable Objects pricing](https://developers.cloudflare.com/durable-objects/platform/pricing/). Recheck published limits, actual plan, shared use, storage headroom, and telemetry before separately authorized external work.

| Resource | Recorded Free planning reference |
|---|---|
| Worker | 100,000 requests/day, 10 ms CPU per HTTP invocation, 128 MB per isolate, 50 external subrequests/invocation, 100 MB Free-zone body ceiling |
| SQLite Durable Objects | 100,000 requests and 13,000 GB-seconds per day, 5 million rows read and 100,000 written per day, 5 GB total storage |
| Logs | 200,000 events/day and three-day retention in the lab reference |

Eight 25 MiB artifacts at 256 KiB each require 800 transfer requests plus 16 authorizations and completions combined, or 0.816% of 100,000. Four ledger calls and ten row writes per unit would yield 3,200 calls and 8,000 writes. Model the larger QRSSMac mix separately. Measure retries, indexes, rejected traffic, challenges, expiry, reconciliation, maintenance, and existing account use. At 200 MiB/day an offline 500 MiB pool holds fewer than three such days even before reserve. Stop admissions when capacity is uncertain. The $0 objective assumes existing capacity.

For future authorized qualification, separate full and final units, authorization, completion, recovery, and maintenance. Require maximum CPU **<10 ms**, p95 **≤7 ms**, and p99 **≤8 ms** per operation. With floor-rounded integer telemetry, conservative sufficient readings are maximum ≤9, p95 ≤6, and p99 ≤7 ms. Preserve failures and per-submission maxima, report cold and warm use, and reject incomplete attribution. Require zero integrity errors on valid inputs, malformed or oversized acceptances, duplicate commits, unbounded reservations, valid resource terminations, and unexpected charges.

The original staged design called for five preliminary attempts per relevant size and variant, at least 30 successful representative 25 MiB trials per viable finalist, and at least 100 representative attempts for a preferred streaming workflow with actual Dropbox. Stop early on failure, orphan, quota risk, missing telemetry, unexpected destination, or cost. Never pool loopback and real-provider counts. These targets give limited rare-tail assurance and do not authorize execution.

## Controls retained from the historical screen

The original screen allowed one canary and one full submission within a five-minute window, six requests, and 27 MiB per application leg. It correlated operation paths with normalized request identifiers, queried a window beginning one second before the attempt, waited 16 seconds before the first poll and 18 seconds before a retry, and capped polling at two attempts per window and three overall. The query limit was 50 events. Failure required stopping, disabling the route, removing the isolated service, and comparing inventories. Preserve a separate independently verified teardown plan for any future authorized experiment. The [offline screen](../../../Development/Qualification/README.md) rechecks only the sanitized event populations and match flags. It cannot rerun provider correlation or establish effective entitlement.

For historical first-attempt cost modeling, the triples of Worker, ledger, and provider calls were A1 (1, 1, 5), A2 (3, 6, 8), B1–B3 (3, 6, 6), and B4–B5 (3, 7, 7). Allow a cold eligibility or proof check for the proposed paths, one Worker and ledger request per status poll, and up to two ledger and four provider calls per completion recheck. Three full attempts debit 75 MiB. At the old 250 MiB daily ceiling, seven days of incomplete sessions could expose 1,750 MiB assuming eventual reclamation. Two rejected requests per second still consume 172,800 requests per day. These illustrations explain why the proposed design needs both admission controls and a global outstanding liability ceiling.

## Independent local reproduction

Use the [development lab](../../../Development/Qualification/README.md) for new local comparisons. Preserve separate run identities, lock and source digests, fixture manifest hashes, and process boundaries. The adapted launcher and fixture paths differ from the historical run. Record unavailable process measurements explicitly and never infer peak memory from endpoint RSS. Keep any new timing series separate from the historical CSV.

On 13 December 2026 the [adapted source snapshot](../../../Development/Qualification/validated-source.sha256) passed a complete local run using the maintained clone and explicit sandbox denial of the experimental worktree. The read probe failed as required. All 62 inherited tests passed with no skips, both additional telemetry tests passed, and the C++ and SSH serializers matched issue and private fixture bytes. All six authorized local loopback actions returned 200, with negative and replay checks passing. The local summarizer verified all 175 attempts across 35 cells. Node 26.15.0, Python 3.15.3, age 1.4.0, Miniflare 5.20261203.0-beta, and workerd 2026-12-03 produced synthetic manifest SHA-256 `61f3d7a45e4c2609403206466e8b6b124dd2282567f25480db5df359e210f291`. Process inspection was unavailable, so workerd RSS remains unknown. This run supplies no new deployed timing or live-provider result.

# Cloudflare Free budget

The target is $0 additional recurring expense with existing capacity. The [qualification evidence](archive/qualification/qualification-evidence.md) contains the full historical tables, methodology, published references, and [sanitized observations](archive/qualification/local-qualification.csv). These are planning inputs. Recheck effective entitlements and shared consumption before any separately authorized external work.

## Decision evidence

On 13 December 2026 the isolated B4 screen sent one synthetic 64 KiB canary and one 25 MiB submission to a private loopback consumer. CPU milliseconds for authorization, upload, and completion were 3, 4, and 2 for the canary and 1, 234, and 1 at full size. The full upload took 658 ms wall time. The sink’s separate 124 ms CPU must never be subtracted. All client calls returned 200. The upload failed the 10 ms reference by a factor of 23.4. The reason the invocation completed remains unknown. This was neither a real Dropbox test nor a percentile study.

The local 175-attempt comparison measured wall time and mock behavior. Supplementary in-memory estimates at 256 KiB chunks were 26.7 ms for controlled streaming and 35.0 ms with SHA-256. These conversation-only process CPU estimates cannot predict deployed invocation cost. Removing server hashing alone supplies no qualification.

## Capacity worksheet

| Resource | Historical Free reference | Illustrative demand |
|---|---|---|
| Worker | 100,000 requests/day, 10 ms CPU per HTTP invocation, 128 MB per isolate, 50 external subrequests per invocation | Eight 25 MiB artifacts at 256 KiB require 800 units and 16 surrounding requests, or 0.816% of daily requests. |
| Durable Objects | 100,000 requests and 13,000 GB-seconds/day | Four calls per unit imply 3,200 transfer calls. Measure duration separately. |
| SQLite | Five million rows read and 100,000 written per day, 5 GB total | Ten writes per unit imply 8,000 transfer writes before other operations. |

Eight examples require a mix respecting the proposed six-per-project cap. Six provisional 50 MiB and two 25 MiB submissions would require 1,400 units and 350 MiB before receipts. Measure indexes, retries, status checks, throttling, expiration, maintenance, malformed traffic, and other account workloads. A small daily request share says nothing about the CPU cost of an individual unit.

## Option A budgets

Use [ADR-019](decisions/ADR-019.md) for the current schedule. Four maximum submissions each give WsprryPi 100 MiB and QRSSMac 200 MiB before receipts. With four 16 KiB receipts per project, 99.9375 MiB and 49.9375 MiB respectively remain in the provisional partitions, subject to provider headroom. At 256 KiB, estimate 400 and 800 units and eight surrounding calls per project. Qualify both accounts independently including any APT consumption. See [the campaign split](archive/qualification/phase-7-authorization.md).

## Historical single-ledger comparison

The following stress scenario predates the four-per-project limit. It remains useful for comparison and cannot be admitted by the current schedule.

Use the [offline report](archive/qualification/upload-qualification.md) and [screen observations](archive/qualification/upload-screen.csv) alongside the published [Workers limits](https://developers.cloudflare.com/workers/platform/limits/) and [Durable Objects pricing](https://developers.cloudflare.com/durable-objects/platform/pricing/). The following arithmetic assumes six 50 MiB and two 25 MiB submissions, one authorization and one completion per submission, and no renewal or rejected traffic. Transfer writes use the earlier hypothetical ten rows per attempt. Actual rows and index costs remain unknown.

| Unit | 25 MiB units | 50 MiB units | Base Worker requests | Transfer writes once | Transfer writes at four attempts | Unit at 0.5 Mbit/s |
|---|---:|---:|---:|---:|---:|---:|
| 128 KiB | 200 | 400 | 2,816 | 28,000 | 112,000 | 2.10 s |
| 256 KiB | 100 | 200 | 1,416 | 14,000 | 56,000 | 4.19 s |
| 512 KiB | 50 | 100 | 716 | 7,000 | 28,000 | 8.39 s |
| 1 MiB | 25 | 50 | 366 | 3,500 | 14,000 | 16.78 s |

At 128 KiB the stressed write estimate alone exceeds the reference daily allowance. At 256 KiB the stressed transfer count is 5,600, or 22,400 modeled Durable Object calls at four per attempt. The 1 MiB unit exceeds the local 12-second deadline at 0.5 Mbit/s before provider latency. A simulated clock exercised all four sizes at 0.5 and 8 Mbit/s. These are ideal payload times. Budget network overhead and provider response time separately.

A full mixed day reserves up to 350 MiB plus 128 KiB of receipts. With maximum receipts and a 1 MiB test reserve, 148.875 MiB of the 500 MiB allocation remains before other liabilities or provider constraints. That cannot cover a second full day at this load. Reject new grants before exhaustion even while the Mac is offline. Recheck effective free capacity independently. These estimates establish neither Free-plan compliance nor an entitlement to spend.

## Acceptance

Measure authorization, maximum and final units, completion, reconciliation, and maintenance separately. Require maximum CPU strictly below 10 ms, p95 at most 7 ms, and p99 at most 8 ms. For floor-rounded observations use conservative integer bounds of 9, 6, and 7 ms respectively. Preserve failures and incomplete attribution. Require zero valid-input integrity mismatches, accepted malformed or oversized objects, duplicate commits, unbounded reservations, and unexpected charges. Require actual provider evidence and [storage enforcement](storage-abuse-prevention.md) before activation. Keep the public path disabled if either fails.

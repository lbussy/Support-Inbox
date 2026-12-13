# Cloudflare Free budget

The target is $0 additional recurring expense with existing capacity. The [qualification evidence](qualification-evidence.md) contains the full historical tables, methodology, published references, and [sanitized observations](local-qualification.csv). These are planning inputs. Recheck effective entitlements and shared consumption before any separately authorized external work.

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

## Acceptance

Measure authorization, maximum and final units, completion, reconciliation, and maintenance separately. Require maximum CPU strictly below 10 ms, p95 at most 7 ms, and p99 at most 8 ms. For floor-rounded observations use conservative integer bounds of 9, 6, and 7 ms respectively. Preserve failures and incomplete attribution. Require zero valid-input integrity mismatches, accepted malformed or oversized objects, duplicate commits, unbounded reservations, and unexpected charges. Require actual provider evidence and [storage enforcement](storage-abuse-prevention.md) before activation. Keep the public path disabled if either fails.

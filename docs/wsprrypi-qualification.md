# Support Inbox · Intake research handoff

**Phase 0 research, 13 December 2026.** Keep unattended public uploads disabled. The deployed single-request streaming screen failed its CPU gate. No tested design established both a pre-storage byte ceiling and sustainable Free operation. The original decision was E, insufficient evidence. Preserve the manual paths. See [measurements and reproduction](qualification-evidence.md) and the [source and retention inventory](qualification-inventory.md).

## What the producers actually do

### WsprryPi

At the reviewed revision, browser jobs collect diagnostics, allow review, and finalize an age artifact for a compiled recipient. The browser offers ciphertext and receipt downloads. A separately signed intake manifest governs release of a File Request destination. Opening it and recording an operator report do not prove delivery. The lab recorded a valid Ed25519 signature on an active generation 1 manifest already expired on 15 November 2026 at 15:33:43 UTC. This historical observation gives no current authorization. Enforce expiry, schema, project, key, endpoint, protocol, minimum client, generation floor, and same-generation digest checks. Preserve local download when routing fails.

The standalone SSH distribution ZIP carries the collector and public key. Its issue command pins the download digest. The client checks the reviewed archive before and after encryption, then checks the Dropbox content hash returned for each direct upload. The ZIP distributes the tool. The diagnostics are TAR.GZ inside age. Preserve explicit consent before disclosure, readable export, anonymous and private cases, and immutable retry bytes. A changed artifact needs fresh consent.

The existing issuer accepts a bodyless request for an issue number, checks a manually enabled unexpired allowance, and atomically reserves issue and UTC-day counts before issuing two 1,800-second, single-use links with server-selected names, strict conflicts, and no autorename. The checkout has an empty issue map and a daily limit of eight. Deployed settings are unknown. Anyone knowing the issue can consume a slot. The client’s 64 MiB readable limit cannot bound arbitrary uploads. The common random remote prefix differs from the receipt’s logical name. Preserve that mapping explicitly. The documented write scope alone cannot support reconciliation reads. Do not assume two Dropbox App Folder registrations share a namespace.

### WsprryPi v1 compatibility checklist

The reference is the Python inspector at the [recorded revision](qualification-inventory.md). Hash the exact UTF-8 receipt before parsing. Preserve the C++ ordered, two-space-indented JSON and Python spaced JSON, both ending in LF. Require a closed object with all 14 keys below. Reject decoded duplicate keys, extras, omissions, coercions, and booleans as integers. The laboratory checker compares actual writer output and a clock-controlled SSH serialization expression against issue and private examples. The latter tests serialization only. The deployed SSH workflow requires an issue.

| Fields | Reference behavior |
|---|---|
| `schema_version`, `project_id`, `upload_state` | Integer 1, `wsprrypi`, and `encrypted_artifact_downloaded`. The state is a producer assertion. |
| `case_id`, `artifact_id` | Three hyphen-separated groups of four uppercase Crockford base32 characters excluding I, L, O, and U, and 32 lowercase hexadecimal digits respectively |
| `created_at_utc`, `bundle_encryption_key_id` | Shape YYYY-MM-DDTHH:MM:SSZ and `wsprrypi-bundle-YYYY-MM`. The timestamp check is lexical. Key approval is separate. |
| `archive_filename`, `encrypted_filename` | Printable ASCII basenames up to 255 characters without slash or backslash, ending in `.tar.gz` and exactly `wsprrypi-support-{case_id}-{artifact_id}.tar.gz.age` respectively |
| `archive_size`, `encrypted_size` | Positive integers up to 64 and 128 MiB respectively in the inspector. The lab additionally requires the archive to be smaller than the ciphertext. The proposed online ciphertext limit is 25 MiB. Keep transport admission separate from existing file compatibility. |
| `archive_sha256`, `encrypted_sha256` | Each is 64 lowercase hexadecimal digits over the corresponding bytes |
| `issue_url` | Null or the exact HTTPS GitHub issue URL for WsprryPi/WsprryPi with a positive one-to-ten-digit decimal number without leading zeros |

Bound the receipt to 16 KiB. Require a single `bundle/manifest.json` up to 256 KiB, at most 4,096 TAR members, 2,048 listed files, 64 MiB per file, and 256 MiB expanded. Compare each safe relative path, byte count, and SHA-256 against the exact nonmanifest inventory. Require schema and contract version 1, matching project and case, project version, creation time, collection options for configuration, full logs, and I²C probe, privacy categories, warnings, support context, and files. Test actual type semantics against the inspector before tightening them.

For `existing_github_issue`, require a canonical issue URL and null description and contact. For `new_github_issue` and `no_github`, require null context URL and nonempty description and contact bounded to 4,096 and 512 characters. A non-null receipt URL must agree. A null receipt URL does not preclude an issue in the archive. Keep distinct outcomes for invalid receipt, unsafe input, key mismatch, ciphertext mismatch, decryption failure, archive mismatch, unsafe archive, invalid manifest, inspection failure, and successful inspection.

### QRSSMac

The native exporter creates an ordinary ZIP with `ditto --keepParent`. Inspect the parent directory and require `support-summary.txt` and `support-bundle-manifest.json`. Confirm legitimate macOS metadata on synthetic native exports before fixing an allowlist. The snake-case v1 manifest describes bundle mode, generation time, application version, Runtime export, app enrichment, selected configuration, and per-artifact ownership, requirement, and collection status. It does not bind an external ciphertext.

Preserve `full` for successful Runtime export, `app_only` for no attempt, and `partial` for incomplete collection with useful evidence. Explain missing conditional files and warnings. Do not require screenshots or crash reports without consent. Reject or quarantine unknown modes. Preserve manual transfer and explicit ZIP import with local fingerprinting, deduplication, and bounded inspection. Retain the label **Legacy submission — sender integrity unverified.** No automatic legacy intake. A future encrypted ZIP needs its own versioned external receipt, approved key, and measured size policy. The proposed 50 MiB limit remains provisional.

## What to carry forward from the lab

The following are experimental controls. They differ from both the existing issuer and the Support Inbox proposal.

| Boundary | Lab policy and residual exposure |
|---|---|
| Eligibility | Canonical open, unlocked issue, excluding pull requests and denial labels. Cache fresh positives for 60 seconds without refreshing on hits. Fail closed on malformed replies, redirects, throttling, and outages. Explicit blocks and suspension override grants. Closure may lag. |
| Anonymous access | Bind synthetic human proof to the declaration and operation. The five-minute pairing model separates the phone reference from the private polling secret. Opening a page never publishes anything. Challenge verification, posting, and identity were simulated. |
| Source and attempts | HMAC a trusted edge IPv4 address or IPv6 /64. Limit authorization attempts to 12 per source and 50 globally per hour before lookup. Shared NAT causes contention, wider rotation evades controls, and pseudonyms remain linkable. Design bounded recovery across source and key changes. |
| Admissions | Four attempts per issue in seven days, three reservations per source per hour, one private per source per day, 20 globally per rolling day, and one unfinished authorization per source for 15 minutes |
| Charges | Reserve up to 25 MiB against 250 MiB per rolling day. Recharge full size for retries and replacement pairs. Three total transfer attempts, four completion attempts before success, 12 status queries, and up to three read-only recovery checks. Account separately for receipts. Expiry releases unused issue slots while daily debits remain. |
| Ownership | One SQLite Durable Object serializes short transactions. Fence leases by operation ID for at most ten minutes within authorization. The prototype stores a digest of a client-generated bearer. Public issuance should guarantee at least 256 random bits server-side and separate operation capabilities from idempotency and recovery proofs. Never use case IDs as grants. |

## Proposed bounded transfer and recovery

1. Bind project, submission, case, artifact, approved mechanism, destination, exact receipt digest, ciphertext length and digest, applicable provider hash, and authorization time to a trusted declaration. Bind completion, provider IDs, and revisions through authenticated updates or a signed completion record. An independently authenticated channel must detect replacement of both files. Keep authorization secrets separate from age keys.
2. Reserve capacity atomically before granting access. Deduct committed pending objects, active and uncertain reservations, quarantined objects, abandoned-session exposure, receipts, and safety reserve without double charging a transition. Check actual remaining account space and unrelated use. Fail closed on unknown capacity. Proposed limits are 500 MiB total, eight admissions per UTC day, six per project, two active submissions, and one operation per submission. Reconcile 30-minute authorization with the 60-minute upload ceiling through bounded renewal only. Include emergency and per-project stops.
3. Investigate sequential Dropbox `upload_session/start`, `append_v2`, and `finish` with 128, 256, 512 KiB, and 1 MiB units. Keep session IDs and OAuth tokens server-side. Reserve exact next offset and length with a fenced lease. Bound actual body reads, require EOF, and check suffixes, deadlines, cancellation, and remaining allowance before forwarding a bounded unit. Evaluate per-call provider hashes. Three retries per unit is a proposal distinct from the lab’s three total attempts.
4. Advance durable offset only on confirmed success. On a lost response, freeze unrelated operations. Reconcile provider offset and identity with the pending operation and byte evidence. Offset alone cannot prove contents. Retry only a confirmed unapplied operation. Otherwise quarantine or abandon with liability retained. An expired lease cannot undo remote writes.
5. Persist commit intent before naming anything. Require exact total, live authorization, exclusive path, and no uncertainty. On lost finish, inspect the reserved destination and reconcile ID, revision, length, and hashes before any retry. Never overwrite conflicts. Verify the receipt separately, allow either arrival order, and make duplicate completion depend on identical bytes. Keep transport completion, public correlation, and human acceptance separate.
6. Qualify provider behavior for partial charges, expiry, offset recovery, conflict handling, throttling, hash semantics, and cleanup. The historical seven-day session lifetime gives no proof of released capacity. Respect Retry-After. Do not release space on local download, timer expiry alone, cancellation, or uncertain deletion. Require confirmed absence of liability or reconciled charges. Start with read-only discovery and separately authorized manual cleanup of exact revisions. Preserve unresolved evidence.

## Reconstruct the historical fault tests

For each of 1, 2, 4, and 8 simultaneous clients, test a four-slot limit, then isolate three races. With an eight-slot issue allowance, independent sources should all succeed, one shared source should admit one unfinished job, and a two-slot global limit should admit at most two. Repeat across a runtime restart with durable SQLite state, suspension, and expiry while the provider is paused. Confirm completion does not reset rolling source charges.

Inject early refusal, midstream failure, slow reads, and a lost third commit response into both B4 and B5. Permit read-only reconciliation after transfer attempts are exhausted. Assert that malformed input leaves no named session object and that partial storage remains charged. For A2, demonstrate the counterexample by storing excess data and observing rejection only afterward. Challenge proofs must fail on a changed hostname, time window, action, source, receipt, or transfer path. Keep public posting separate from opening a page or observing transfer status.

## Local verification and negative tests

Persist discovered objects and revisions transactionally before advancing a cursor. Resume pagination or re-enumerate expired cursors. Invalidate stale checks on replacement. Reconcile interrupted downloads, private staging, promotion, and SQLite jobs after restart. Review unmatched pairs at 14 days without automatic deletion.

Verify the bounded raw receipt against the authenticated record. Validate the project contract, path mapping, provider revision, and actual ciphertext length. Stream ordinary SHA-256 alongside SHA-256 of concatenated binary SHA-256 digests of consecutive 4 MiB blocks, including any short tail. For empty input hash the empty digest sequence. Compare each hash with its own declaration or provider metadata. Require explicit decryption approval, project-scoped Keychain identity, maintained age implementation, authenticated EOF, bounded output, and original archive size and SHA-256 before inspection. Never log filenames, receipts, source addresses, tokens, or payloads. Hash agreement cannot authenticate a reporter.

| Regression to carry forward | Required observation |
|---|---|
| Alternate valid serializations, duplicate escaped keys, altered raw receipt, swapped pair, cross-project key, or false ordinary digest with correct provider hash | Preserve legitimate formats and prevent promotion on any failed binding |
| Short, excess, unknown-length, and stalled streams, split age prefix, bad last tag, or cancellation after a provider write | Enforce actual limits, stop both ends, retain uncertain liability, and expose no plaintext |
| Concurrent replay, stale lease return, lost final retry, restart after intent, interrupted receipt, or duplicate completion with changed bytes | One owner, one destination, durable reconciliation, no duplicate acceptance, and no silent overwrite |
| Source rotation, cache expiry, proof replay, suspension, or rejected-request flooding | Bound lookups and grants, fail closed, and recognize residual Free-plan exhaustion risk |
| Empty input, 4 MiB and project limits at minus one, exact, and plus one byte | Check both digest algorithms independently and separate hashing validity from admission |
| Traversal, links, special entries, case or Unicode aliases, nested archives, inconsistent headers, decompression bombs, or disk exhaustion | Bound actual extraction in private descriptor-relative staging. Reject unsafe paths and collisions. Never execute or automatically preview members. |
| Offline backlog, changed revision, cursor reset, crash during promotion, or ambiguous cleanup | Preserve evidence, invalidate stale results, reconcile state, and require explicit disposition |

No implementation, public activation, external qualification, credential access, or deletion is authorized by this record.

## Migration boundaries

Before replacing either existing route, exercise suspension, manual fallback, rollback, old-client compatibility, and outstanding-grant reconciliation. Preserve a verified private pair through posting failures, closed issues, and deleted notes. A prepared note leaves correlation pending until separately confirmed. A bounded public read can check the canonical issue and exact case note. No automatic posting or private notification authority follows. Isolate each project's policies, credentials, recipients, quota state, and provider roots. Retire manual allowances and File Request routes only under separate authorization after old grants and links have been accounted for.

For repeatable local investigations use the [development-only qualification harness](../Development/Qualification/README.md). Its simulated policies confer no production eligibility.

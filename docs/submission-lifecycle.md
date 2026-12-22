# Submission lifecycle and outcomes

Every state preserves the [untrusted-content policy](decisions/ADR-028.md). Acceptance records a support decision only. Quarantine blocks processing of suspect material. Other material still requires containment.

This is a behavioral specification for coordinated delivery. The [current local paths](architecture.md) have distinct evidence. Standard projects record pending and inspected cases under a pinned definition, preserve blocked evidence, and require fresh consent for encrypted reinspection. They do not acquire a trusted declaration through folder discovery. The [Phase 3 implementation](data-model.md) covers synthetic acquisition, retries, storage, and recovery up to unverified possession. The [Phase 4 verifier](cryptographic-validation.md) returns transient transport and archive digest results. Manual [inspection](archive-inspection.md) adds transient inventory and collection quality plus durable local duplicate and quarantine handling. The sample inbox uses fictional cases. Each transition is conditional on the same [trusted identity](../Contracts/Common/declaration.md), job owner, and current object revisions. Repeated observations of an identical revision are idempotent.

## Three independent dimensions

| Dimension | Allowed progression | Guard |
|---|---|---|
| Transport | Discovered → awaiting counterpart → ready to download → downloading → downloaded | Match both roles to one project and submission. Persist metadata with each discovery cursor. Check revisions and actual byte limits before marking local possession. |
| Verification | Not checked → verifying transport → transport checks passed → awaiting decryption → decrypting → decrypted → inspecting archive → inspected → ready for review | Each mandatory [cryptographic check](cryptographic-validation.md) and [archive rule](archive-inspection.md) must pass in order. Initial decryption requires explicit maintainer approval. |
| Disposition | Unreviewed → accepted → resolved → retention review | Only an explicit maintainer decision can accept a ready submission. Rejection is separate. Review intervals never imply deletion. |

Track per-check results as pending, passed, failed, blocked, or not applicable, with the reason, profile version, input revisions, and time. A failed or blocked mandatory result prevents promotion. Never convert missing evidence into not applicable. The coordinator’s committed state describes remote availability only. Receipt arrival, download, decryption, and inspection must remain distinguishable.

Manual ordinary QRSSMac ZIP import enters downloaded with a local fingerprint and **Manual import · Unencrypted legacy ZIP** Record inspection and human review independently, retain the label even after resolution, and never claim independent delivery evidence or encrypted acceptance. Historical encrypted pairs without declarations may be preserved for explicit review but cannot pass declaration verification.

## Failure policy

| Classification | Trigger | Action |
|---|---|---|
| Waiting | Missing object, incomplete commit, or delayed declaration | Retain evidence and reconcile. Review unmatched items after 14 days. |
| Retry pending | Offline, throttling, timeout, or temporary service failure | Respect provider delay and back off. Persist counts. After three automatic processing retries require review. Never repeat an uncertain write blindly. |
| Authorization required | Revoked access or missing approved identity | Pause affected work and preserve ciphertext. Restore authority or select an approved key explicitly. |
| Unsupported | Unknown version, project profile, archive type, or mode | Stop and request review. Never downgrade to a weaker profile. |
| Stale | Revision, identity, or path changed | Cancel dependent jobs, invalidate current results, retain earlier evidence, and rediscover. A prior human decision applies only to its original revision. |
| Quarantined | Invalid binding, unsafe input, authentication failure, conflicting destination, or malformed inventory | Isolate and prevent promotion. Require explicit review. No automatic resend, execution, or deletion. |
| Resource blocked | Inadequate disk, time, or memory | Stop safely and reconcile temporary files. Distinguish environmental shortage from hostile limit violations. |
| Cleanup pending | Approved deletion lacks confirmation | Keep remote liability charged until exact outcome is known. Record removed only for confirmed targets. |

Retain WsprryPi outcomes invalid_receipt, unsafe_input, key_mismatch, ciphertext_mismatch, decrypt_failed, archive_mismatch, unsafe_archive, invalid_manifest, inspection_failed, and inspected. Keep unexpected inspection_failed blocked for investigation. Keep a missing key distinct from an actual key mismatch. Only inspected supports a successful inspection result. Use stable reasons and sanitized metadata in logs, never payload excerpts.

## Recovery invariants

Restart from the last durable checkpoint after a crash, sleep, or lost connectivity. Reconcile private temporary files with job intent before resuming or removing anything. A file promoted before a database commit must be independently matched to verified bytes before state adoption. Reject stale job completions. Restore an expired cursor by bounded enumeration, deduplicating by namespace, ID, and revision. Recheck trusted state before presenting an interrupted review as current. Keep acknowledgment and cleanup operations separately idempotent. Maintain the [remote liability ledger](storage-abuse-prevention.md) through all local transitions.

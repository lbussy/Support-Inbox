# Phase 10 · Local maintenance and recovery

## Operator guide

Open **Maintenance** in the WsprryPi inbox. The count flags review reminders, staging files, and incomplete reconciliation. Refresh reads local history. Use **Check Now** in the inbox for a new inventory. A completed listing can still have outstanding downloads. Unknown usage means the scan cannot establish a total. Local storage covers the reader vault, excluding the separate inspection store, database, and backups.

Choose one observation by its reference. Private submissions use local references. The short codes beside sizes distinguish observed IDs and revisions without exposing paths. The stored evidence includes the full scope, IDs, revisions, sizes, and content hashes. A missing partner may arrive later. Historical observations remain separate from current candidates. Replacements get separate records. Age begins at observation by this workflow, never at a guessed upload date.

- Keep retains an active case. Hold blocks disposition changes until released. Resolve starts the review interval. Reopen or keep clears it. Reject records an explicit review decision. No action changes transport, grants permission to open a member, or removes a file.
- Incomplete observations are due at 14 days. Resolved cases default to 90 days. Adjust the reader-wide reminder between 30 and 90 days. Quarantine, rejection, and suspect dates need manual review. Dates never grant cleanup authority.
- **Archive Both Downloads** pins the existing receipt and ciphertext in Incoming. Both downloads must be current. For private submissions first use the ordinary inspector to validate the redemption. The contact book is insufficient. Archiving frees zero bytes and performs no decryption.
- **Inspect Local Archive** rechecks both members and the saved private binding even after disappearance. Approval, decryption, and structural checks run through the same inspector. All diagnostic content stays untrusted. A blocked copy requires investigation. Do not move files to Retained or Verified.
- Remote removal is unavailable. Potential bytes describe the pair at the last observation. Proposed removal is zero. No quota change, account lookup, grant refund, or PIN recovery follows from a decision. A still-usable or unknown upload prevents cleanup.

## Recovery

Preserve the original private root. Schema 3 adds maintenance history, retained references with SHA-256 digests, and operation journals in one transaction. If migration fails, stop, preserve the database and companion files, and retry against a private copy after addressing storage or version problems. Never reset the store or downgrade. Older inventory needs reconciliation. Keep the authorized reader binding unchanged.

Use the existing coordinator backup API with a fresh private sibling. Check for successful completion before using the destination. It includes retained pairs and the database. Preserve all other downloads, manual inspection records, and staging separately. An interrupted destination is incomplete. Never merge it into the source. Restore to an isolated private root, reopen with compatible software, and reconcile missing files and interrupted jobs. Compare both member lengths and hashes through guarded review. Preserve uncertain files and any unexpected legacy contents. Do not clear an operation or infer success from absence.

## Offline boundary and review

The conditional provider, confirmation, and reconciliation implementation is confined to the DropboxIntegration test target. Only that target models deletion. A preview binds the original evidence, scope, decisions, policy revision, inventory generation, remaining targets, byte estimate, and session. A durable intent precedes any dispatch. Each member has a recorded outcome. An interruption requires reconciliation. An exact provider receipt can establish credit once. The unchanged survivor needs a new confirmation. A stale listing or an unbound absence earns no credit. [ADR-015](decisions/ADR-015.md) remains open. Gate I is separate.

### Adversarial findings and corrections

- **High** · The first recovery matrix stopped with a pending second member on replacement drift. Validate before marking pending and again at dispatch. Require operation-bound proof for survivor eligibility after a listing refresh. Preserve liabilities for lost responses on either member.
- **High** · A size-only backup read could propagate same-length corruption. Recheck the inspected download digest inside the archive transaction and the pinned digest before backup. Test a failed second pin, low space, corrupted bytes, and interruption during the backup write.
- **Medium** · Final-page-only observation could postpone a reminder across an interrupted scan. Persist isolated observations with the page checkpoint. Preserve age across restart. A policy or disposition change followed by reversal now invalidates the old preview through a fresh durable revision.
- **Medium** · The first maintenance accessibility check missed the rendered title. Add an explicit label and check accessible text values. Limit list height to leave the reminder visible. The synthetic shell checks both appearances.

### Local evidence

Use the [development commands](development.md) and [offline contract launcher](../Tests/Contracts/README.md). The version 2 fixture faults the version 3 transaction and verifies the original and pre-upgrade backup independently. The archive tests cover restart, PIN binding, disappearance, corruption, and isolated backup restoration. The encrypted contract probe restores a retained pair and repeats refusal and approval through direct inspection. The offline fault matrix exercises restart, backup, stale approvals, provider drift, conditional targeting, cancellation, failed dispatch, lost responses, and repeated reconciliation.

No real profile, installed app, interactive VoiceOver session, live provider qualification, distribution signing, or deployment was used. The existing metadata limit still applies. Preserve evidence and investigate storage errors if history fills the database. A provider would need independent authority and atomic compare-and-remove before any live work could be considered.

# Phase 10 · Local maintenance and recovery

## Operator guide

Open **Maintenance** in the WsprryPi inbox. The count flags review reminders, staging files, and incomplete reconciliation. Refresh reads local history. Use **Check Now** in the inbox for a new inventory. A completed listing can still have outstanding downloads. Unknown usage means the scan cannot establish a total. Local storage covers the reader vault, excluding the separate inspection store, database, and backups.

Choose one observation by its reference. Private submissions use local references. The short codes beside sizes distinguish observed IDs and revisions without exposing paths. The stored evidence includes the full scope, IDs, revisions, sizes, and content hashes. A missing partner may arrive later. Historical observations remain separate from current candidates. Replacements get separate records. Age begins at observation by this workflow, never at a guessed upload date.

- Keep retains an active case. Hold blocks disposition changes until released. Resolve starts the review interval. Reopen or keep clears it. Reject records an explicit review decision. No action changes transport, grants permission to open a member, or removes a file.
- Incomplete observations are due at 14 days. Resolved cases default to 90 days. Adjust the reader-wide reminder between 30 and 90 days. Quarantine, rejection, and suspect dates need manual review. Dates never grant cleanup authority.
- **Archive Both Downloads** pins the existing receipt and ciphertext in Incoming. Both downloads must be current. For private submissions first use the ordinary inspector to validate the redemption. The contact book is insufficient. Archiving frees zero bytes and performs no decryption.
- **Inspect Local Archive** rechecks both members and the saved private binding even after disappearance. Approval, decryption, and structural checks run through the same inspector. All diagnostic content stays untrusted. A blocked copy requires investigation. Do not move files to Retained or Verified.
- Potential bytes describe the last observed pair. Only an explicit preview identifies the proposed targets. A successful removal leaves local storage, spent grants, and PIN history unchanged. Never infer quota recovery from the result.

## Recovery

Preserve the original private root. Schema 3 adds maintenance history, retained references with SHA-256 digests, and operation journals in one transaction. If migration fails, stop, preserve the database and companion files, and retry against a private copy after addressing storage or version problems. Never reset the store or downgrade. Older inventory needs reconciliation. Keep the authorized reader binding unchanged.

Use the existing coordinator backup API with a fresh private sibling. Check for successful completion before using the destination. It includes retained pairs and the database. Preserve all other downloads, manual inspection records, and staging separately. An interrupted destination is incomplete. Never merge it into the source. Restore to an isolated private root, reopen with compatible software, and reconcile missing files and interrupted jobs. Compare both member lengths and hashes through guarded review. Preserve uncertain files and any unexpected legacy contents. Do not clear an operation or infer success from absence.

## Offline boundary and review

The [cleanup engine](../Packages/DropboxIntegration/Sources/DropboxIntegration/Removal.swift) and [Dropbox adapter](../Packages/DropboxIntegration/Sources/DropboxIntegration/DropboxRemoval.swift) are part of the Mac source. Confirmation binds exact targets, revisions, scope, policy, decision, estimate, and session. Each dispatch is journaled separately. The [approved policy](decisions/ADR-015.md) retains the live qualification boundary.

### Adversarial findings and corrections

- **High** · The first recovery matrix stopped with a pending second member on replacement drift. Validate before marking pending and again at dispatch. Require operation-bound proof for survivor eligibility after a listing refresh. Preserve liabilities for lost responses on either member.
- **High** · A size-only backup read could propagate same-length corruption. Recheck the inspected download digest inside the archive transaction and the pinned digest before backup. Test a failed second pin, low space, corrupted bytes, and interruption during the backup write.
- **Medium** · Final-page-only observation could postpone a reminder across an interrupted scan. Persist isolated observations with the page checkpoint. Preserve age across restart. A policy or disposition change followed by reversal now invalidates the old preview through a fresh durable revision.
- **Medium** · The first maintenance accessibility check missed the rendered title. Add an explicit label and check accessible text values. Limit list height to leave the reminder visible. The synthetic shell checks both appearances.

### Local evidence

Use the [development commands](development.md) and [offline contract launcher](../Tests/Contracts/README.md). The version 2 fixture faults the version 3 transaction and verifies the original and pre-upgrade backup independently. The archive tests cover restart, PIN binding, disappearance, corruption, and isolated backup restoration. The encrypted contract probe restores a retained pair and repeats refusal and approval through direct inspection. The offline fault matrix exercises restart, backup, stale approvals, provider drift, conditional targeting, cancellation, failed dispatch, lost responses, and repeated reconciliation.

No real profile, installed app, interactive VoiceOver session, live provider qualification, distribution signing, or deployment was used. The existing metadata limit still applies. Preserve evidence and investigate storage errors if history fills the database. A provider would need independent authority and atomic compare-and-remove before any live work could be considered.

## Submission actions on this Mac

Select one WsprryPi issue or private submission. Use **Actions**, right-click the selected row, or open **Maintenance**. **Review in Maintenance** selects the matching durable pair. The short reference distinguishes follow-ups. All content remains untrusted. This follow-up is local source work and has not been installed.

- **Copy Link** (⇧⌘C) copies a local Support Inbox URL. Paste it into a note. Opening it on this Mac with the matching installation and reader history brings up the record, including a retained record after disappearance. It never grants access or starts inspection. Other apps and clipboard sync can carry the reference elsewhere. A different account, missing history, or malformed link should produce an unavailable message. Finish an active review before opening another link.
- **Show in Finder** (⇧⌘R) selects the original encrypted bundle and receipt. In Settings → Accounts choose **Choose Incoming…** and select the actual synced WsprryPi Incoming directory for this reader. Your selection establishes trust. Replace or forget the folder if the account or directory changes. Make both originals available offline and run **Check Now**. If the pair is stale, incomplete, quarantined, or changed, selection stops. Finder changes can sync elsewhere. Internal archive members remain isolated.
- **Delete from Dropbox…** opens review. In an authorized installation use Settings → Accounts → **Authorize Cleanup…** for a separate grant on the configured account. **Forget Cleanup Grant** removes its local token. The original reader grant is unchanged. The app also needs the existing authenticated grant-history access for issue and private uploads.
- In Maintenance archive both downloads. Inspect and resolve, or explicitly reject the exact pair. Release any hold only when appropriate. Wait at least 60 minutes from recorded issuance. Check the current inventory. Review the exact files, reference, and bytes, then confirm the individual removal or cancel. A successful removal can remove synced originals on every device. Local archives and links remain available. The follow-up check does not resume paused monitoring.

### Provenance and recovery

The folder choice is local to the reader namespace. The app cannot distinguish an operator-selected identical copy from a synced original. Replacing a path after the final identity check and before Finder displays it remains possible. The app never deletes through this folder.

For an interrupted operation preserve the database and archives. Open **Delete from Dropbox…** for the original Maintenance record and choose **Reconcile Previous Removal**. Reconciliation reads metadata without resending. If the original is unchanged, start a fresh preview. If the first removal is confirmed, review only the unchanged survivor. If a response was lost and the original is absent or replaced, keep the unresolved charge and investigate manually. Never target a replacement, reset the journal, or restore an old approval. A failed refresh leaves usage stale. Run **Check Now** before relying on the list.

### Adversarial review

- **High** · Scans or decisions could interleave after a check. The engine now fences final validation and dispatch, checks overlapping operations and holds, rechecks the provider epoch, and keeps uncertain intent durable. The matrix runs against the extracted engine.
- **High** · Survivor approval could display both originals, and failure could appear successful. Confirm only the remaining targets and require durable confirmation of the entire original pair before reporting completion.
- **Medium** · macOS path standardization rewrote the private fixture root. Explicit component validation, no-follow opens, file identity checks, and digest comparison replaced that comparison. Tests cover copied directories, wrong scope, stale selections, missing files, hard links, symlinks, same-size changes, and swaps.
- **Medium** · Repeated navigation during startup or an existing review could misdirect selection. Queue one bounded URL, resolve only against the configured history, and refuse retargeting. The shell exercises cold and warm route handling without invoking Launch Services.

The approved adapters were exercised with synthetic accounts, temporary local directories, injected Finder selection, and scripted HTTP. The tests cover the one-hour boundary, incorrect scope and folder, replacement, denial, mismatched response, and response loss on either file. No production grant, live cleanup, Finder handoff, installed URL routing, or interactive VoiceOver test was performed.

# Phase 10 · Local maintenance and recovery

## Operator guide

Open **Maintenance** in the WsprryPi inbox. The count flags review reminders, staging files, and incomplete reconciliation. Refresh reads local history. Use **Check Now** in the inbox for a new inventory. A completed listing can still have outstanding downloads. Unknown usage means the scan cannot establish a total. Local storage covers the reader vault, excluding the separate inspection store, database, and backups.

Choose one observation by its reference. Private submissions use local references. The short codes beside sizes distinguish observed IDs and revisions without exposing paths. The stored evidence includes the full scope, IDs, revisions, sizes, and content hashes. A missing partner may arrive later. Historical observations remain separate from current candidates. Replacements get separate records. Age begins at observation by this workflow, never at a guessed upload date.

- Keep retains an active case. Hold blocks disposition changes until released. Resolve starts the review interval. Reopen or keep clears it. Reject records an explicit review decision. No case decision changes transport, grants permission to open a member, or removes a file.
- Incomplete observations are due at 14 days. Resolved cases default to 90 days. Adjust the reader-wide reminder between 30 and 90 days. Quarantine, rejection, and suspect dates need manual review. Dates never grant cleanup authority.
- **Archive Both Downloads** pins the existing receipt and ciphertext in the private reader store. Both downloads must be current. For private submissions first use the ordinary inspector to validate the redemption. The contact book is insufficient. Archiving frees zero bytes and performs no decryption.
- **Inspect Local Archive** rechecks both members and the saved private binding even after disappearance. Approval, decryption, and structural checks run through the same inspector. All diagnostic content stays untrusted. A blocked copy requires investigation. Do not move files to Retained or Verified.
- Deleting synced originals leaves existing archives, spent grants, and PIN history unchanged. Only a later inventory can confirm Dropbox usage.

## Recovery

Preserve the original private root. Schema 3 adds maintenance history, retained references with SHA-256 digests, and operation journals in one transaction. If migration fails, stop, preserve the database and companion files, and retry against a private copy after addressing storage or version problems. Never reset the store or downgrade. Older inventory needs reconciliation. Keep the authorized reader binding unchanged.

Use the existing coordinator backup API with a fresh private sibling. Check for successful completion before using the destination. It includes retained pairs and the database. Preserve all other downloads, manual inspection records, and staging separately. An interrupted destination is incomplete. Never merge it into the source. Restore to an isolated private root, reopen with compatible software, and reconcile missing files and interrupted jobs. Compare both member lengths and hashes through guarded review. Preserve uncertain files and any unexpected legacy contents. Do not clear an operation or infer success from absence.

## Offline boundary and review

The [recovery engine](../Packages/DropboxIntegration/Tests/DropboxIntegrationTests/SimulatedRemoval.swift) remains available to synthetic tests. There is no production Dropbox removal adapter. Preserve legacy operation journals for investigation. Never replay them.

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
- **Show in Finder** (⇧⌘R) selects the original receipt and encrypted bundle together.
- **Delete…** shows both filenames. Choose **Move to Trash** to move them out of Incoming on this Mac. Cancel leaves both in place. Dropbox desktop can sync these changes to other devices. The app does not verify remote deletion or reclaimed space.

### Setup and recovery

In **Settings → Accounts**, choose **Choose Incoming…** once for the reader. Select the actual synced WsprryPi Incoming folder. An identical copy also passes the file checks, so verify the folder before choosing it. Use **Replace Incoming…** if it moves, or **Forget Folder** to disable both actions.

Both actions are gray until the selected current pair matches the recorded names, sizes, and content hashes and both files are readable locally. Make online-only files available offline. Delete also requires permission to remove both files. Unlock locked files in Finder. Neither action requests Dropbox access. The read-only reader still handles inventory and downloads separately.

Case decisions, holds, inspection, archiving, and upload age do not gate local file operations. If you want a pinned archive, use **Archive Both Downloads** before deleting. Delete leaves existing archives and history alone. The inbox can still list the submission until Dropbox syncs and a reader check completes.

The two moves are separate. If interrupted, check Incoming and Trash for both names. Restore the receipt from Trash if only the receipt moved and you want the pair back. The app never retries automatically or falls back to permanent deletion. It never uses old cleanup credentials. Removing the workflow does not revoke previously issued credentials.

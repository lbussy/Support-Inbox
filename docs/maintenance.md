# Inbox, Archived, and recovery

## Submission actions on this Mac

These archive and link actions apply to the legacy reader. Standard projects use Open Case and [project history](getting-started.md#try-the-controls-with-disposable-files).

**Inbox** lists unarchived, complete submissions in the WsprryPi folder selected under **Settings → Projects**. **Archived** lists submissions moved there, including those saved before this update and those whose originals are gone. Search or sort either list. Double-click a row or press ⌘Return to inspect it. Archive contents remain untrusted. Decryption still requires approval.

Switch mailboxes at the top of the sidebar. Project and status counts follow the selected mailbox. The [detail pane](development.md#reviewing-submissions) shows the last recorded checks. Selecting a row never starts decryption.

Select one row and open **Actions**, or right-click the selected row.

- **Copy Link** (⇧⌘C) copies a plain-text `file://` URL to the original encrypted `.tar.gz.age` file. Paste it into your notes. The URL works without Support Inbox in apps that open local file URLs. It includes the local path, which can reveal your Mac username. Spaces and special characters are URL-encoded. There is no upload or sharing request.
- **Show in Finder** (⇧⌘R) selects both originals in the project folder.
- **Mark as Resolved** moves a submission from Needs Review to Resolved after inspection passes. **Reopen** returns it to Needs Review. Both actions work in either mailbox, including for a saved copy whose originals are gone. The active filter may hide the row after the change. The decision stays with that exact pair across checks and restarts. It does not change files, inspection results, or GitHub issues. Pending and Quarantine are automatic. A legacy hold still locks review status.
- **Archive** saves a private copy of both files without moving them. The submission disappears from Inbox and appears in Archived, even after folder checks and restarts. Inspect private PIN submissions first to verify redemption. Quarantined submissions cannot be archived.
- **Restore to Inbox** in Archived returns the submission to Inbox. Both matching originals must be available locally. The app keeps the private copy and never writes files back to the monitored folder. If a later scan finds the originals missing or replaced, the saved copy appears in Archived again. A replacement gets its own Inbox row. If the folder is temporarily unavailable, look in Archived for the saved copy. Restored rows return to Inbox when the same pair is available again after a failed scan.
- **Delete…** in Inbox moves the originals to Trash and keeps any private copy. In Archived, **Delete…** moves both the matching originals and the private copy to Trash and removes the row. If the originals are already gone or replaced, confirm deletion of just the private copy. A sync client may propagate removal of originals to other devices.

Copy Link and Show in Finder are disabled if the matching originals are unavailable, even when viewing a saved copy. Make online-only files available locally. Deleting originals also requires permission to remove both files. Archived deletion requires a successful project folder check. Use Check Now if the folder has changed. A replacement submission at the same path is a separate row.

A file URL points to a location. Moving or deleting the original breaks the link. Replacing the file at that path changes what the link opens. Archiving does not redirect the URL. Use Archived to inspect the saved copy. Older `support-inbox://submission/…` links still resolve through local history to a matching archive or current submission. Missing records never redirect to another submission.

The former Maintenance window, retention reminders, and storage counters remain retired. Existing history stays in the local database. No automatic deletion runs.

### Interrupted moves

The moves are separate. Archived deletion checks the folder again before removing the private files. If the originals moved but private removal failed, check Archived and Trash before retrying. Private files have internal UUID names. If interrupted, check Incoming and Trash for both names. Restore the receipt from Trash if only the receipt moved and you want the pair back. The app never retries automatically or falls back to permanent deletion. It never uses old cleanup credentials. Removing the workflow does not revoke previously issued credentials.

## Recovery

This section covers the legacy archive store. For standard projects use [manual store recovery](data-model.md#standard-project-recovery).

Preserve the original private root. Schema 3 introduced maintenance history, retained references with SHA-256 digests, and operation journals in one transaction. If migration fails, stop, preserve the database and companion files, and retry against a private copy after addressing storage or version problems. Never reset the store or downgrade. Older inventory needs reconciliation. Keep the authorized reader binding unchanged.

Use the existing coordinator backup API with a fresh private sibling. Check for successful completion before using the destination. It includes retained pairs and the database. Preserve all other downloads, manual inspection records, and staging separately. An interrupted destination is incomplete. Never merge it into the source. Restore to an isolated private root, reopen with compatible software, and reconcile missing files and interrupted jobs. Compare both member lengths and hashes through guarded review. Preserve uncertain files and any unexpected legacy contents. Do not clear an operation or infer success from absence.

## Offline boundary and review

The [recovery engine](../Packages/DropboxIntegration/Tests/DropboxIntegrationTests/SimulatedRemoval.swift) remains available to synthetic tests. There is no production Dropbox removal adapter. Preserve legacy operation journals for investigation. Never replay them.

### Local evidence

Use the [development commands](development.md) and [offline contract launcher](../Tests/Contracts/README.md). The version 2 fixture faults the version 3 transaction and verifies the original and pre-upgrade backup independently. The archive tests cover restart, PIN binding, disappearance, corruption, and isolated backup restoration. The encrypted contract probe restores a retained pair and repeats refusal and approval through direct inspection. The offline fault matrix exercises restart, backup, stale approvals, provider drift, conditional targeting, cancellation, failed dispatch, lost responses, and repeated reconciliation.

No real profile, installed app, interactive VoiceOver session, live provider qualification, distribution signing, or deployment was used. The existing metadata limit still applies. Preserve evidence and investigate storage errors if history fills the database. A provider would need independent authority and atomic compare-and-remove before any live work could be considered.

# Phase 16 offline walkthrough

**Case 26.** The owner deferred the independent onboarding and recovery walkthrough until another project is added. It was not run and does not block Phase 16.

Development candidate only. Use a disposable Mac account, a network-denied test environment, and synthetic folders outside any sync service. Never use this procedure on the active intake store. Do not install a schema 4 development build over the working installation. Keep an untouched private copy of each older database and its matching vault for rollback. An earlier reader will reject schema 4.

## Materials

Use a candidate with the [standard producer kit](../../Contracts/Standard/README.md), pre-generated test files, and independently verified paths and SHA-256 values for age and age-keygen. Keep identities outside the simulated parent. The developer preparing the kit must provide the two private read-only disposable identities, their corresponding public recipients, the two manual ZIPs, and the two encrypted pairs. The operator needs no generator or terminal. In each pair the submission filename is the same across projects.

## Onboard and review

1. In Settings → Projects, choose a dedicated empty Support Inbox parent. In Finder create Weather and Radio immediately inside it. Leave the app running. Expect both folders within five minutes even without event hints. Check Now requests an earlier scan. No submission should appear before setup. Record any unavailable, redirected, or missing folders.
2. Choose Set Up for each. Confirm the permanent IDs weather and radio against the producer. Use the default template without adding JSON. Import each corresponding manual ZIP. Select the project in the inbox sidebar, search by permanent ID, and choose Open Case. Project History also lists cases by project. An inventory match does not establish sender identity or diagnostic completeness. An intentionally crossed ZIP must be blocked only in the selected project.
3. Under Tools, pin the two executables separately with their independently trusted digests. Under each project choose Enroll Encryption Key. Enter test-key and the public recipient supplied for that project. Choose its matching private read-only identity. If Keychain, executable verification, or identity matching fails, stop encrypted setup. Manual ZIP review remains separate. Never grant an alternate key automatically.
4. Start Monitoring for each approved project. Copy only the encrypted pairs into the corresponding application roots. Deliver the receipt first in one folder and last in the other. Confirm only complete matching pairs reach pending review. Select the pending case in the inbox, choose Open Case → Decrypt, select the exact receipt, and cancel. Repeat and approve once. Require a separate approval on every reinspection. Missing or changed receipts require the original bytes. Pause monitoring, choose Import Pair with a separately selected receipt and adjacent ciphertext, and check that the same pair coalesces. For a conflict, preserve both sources and ask the producer to encrypt again under a fresh UUID.
5. Use Manage Project to review optional Configuration/weather.json and Branding/icon.png or Branding/logo.png. Use the supplied revision 2 [example](../../Contracts/Standard/weather.json) with weather.zip. Use only static, non-interlaced, 8-bit RGB or RGBA PNGs without ancillary chunks, at most 512 × 512 and 1 MiB each. Confirm the displayed source and digest. Read each SHA-256 value as two consecutive lines of 32 characters. For conflicting local and folder files, Apply Folder Changes stays unavailable until you select Use the folder copy instead. Cancel once and verify the active revision before repeating. Branding alone needs no ZIP. A corrupt asset should prevent the selected batch. Review Configuration Only to omit it. Reset Branding explicitly removes imported pixels.
6. For local overrides, export once to Projects. Show Projects Folder opens the private proposal directory. Leave the two protected reference copies unchanged. Edit a copy named exactly after the ID and advance its revision above the highest retained value. Reload Definitions reads local files only. Check each change with a synthetic ZIP. Cancel and repeat with an intervening file replacement. Neither should publish changes. Review Revisions permits selecting a retained version for future work after validation. Previously accepted files left on disk show No change after rollback. Review the active and highest accepted revisions before editing again. Prior cases retain their admission revision.
7. Under Tools, back up to a new sibling folder under the test account’s Library/Application Support. The backup includes private originals. Keep it local and protected. Quit before testing restore. Use an isolated copy in a fresh test account with no reader preferences or source folders. Check history and reinspection. Encrypted cases need separately restored access to the matching key and the identical receipt. Monitoring requires explicit authorization after restore. Never overwrite evidence from a newer store.

## Independent acceptance checks

Repeat the walkthrough on a clean test installation and on a disposable upgraded copy with a known legacy submission. Check that the legacy case appears once after a rescan. Do not point either reader at active intake. If a step fails, record the last successful step, preserve the test copy, and stop that scenario.

| Exercise | Expected observation |
| --- | --- |
| Deny access to the disposable identity and retry the manual ZIP | No alternate identity is tried. Manual ZIP review remains available. |
| Lock during an approved encrypted review, then unlock | No successful preview appears from the old approval. Select the original receipt and approve again. |
| Revoke the test key while monitoring is paused | The old case retains its recipient binding. Confirm the original public recipient independently before restoring test access. |
| Restore without the parent, then reconnect it | History remains available. The restored watcher stays paused until explicitly reauthorized. |

Use only disposable identities during these checks. Restore the previous test prerequisites between scenarios. Do not put an identity, report, receipt, or account detail in a result record.

## Record

Record the candidate digest before and after, OS version, clean or upgraded starting schema, instructions revision, both application IDs, expected and observed outcomes, and any steps requiring help. Record no secret, receipt contents, or diagnostic plaintext. Repeat after any material change.

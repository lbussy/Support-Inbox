# Local macOS development

For every delivery path, confirm that **Untrusted diagnostic content** remains visible during preview. Direct Dropbox review and manual import have different labels, even for identical bytes. Decryption consent authorizes one local inspection. It cannot establish the producer’s identity.

The Mac app uses Swift 6, SwiftUI, AppKit, and ServiceManagement. Use an Apple silicon Mac with Xcode 16 or later and a macOS 14 or newer SDK. macOS 14 is the deployment target for Observation and the native empty state. Only the current development host has been exercised. The identifier `local.development.SupportInbox` is for local builds. Use [your own local signing configuration](release-qualification.md#developer-responsibilities) for Keychain operations. The maintainer does not distribute a binary.

## Build and run

Use a clean local checkout of the revision under review. Quit other copies and run one shell check at a time on an unlocked desktop with window capture available. Use a new Bash session in the repository root. Follow the [evaluation prerequisites and setup](getting-started.md#run-a-private-evaluation). For an engineering build of your checkout, run just the lines between the “Begin shared build and fixture setup” and “End shared build and fixture setup” comments. Keep the same shell open. This builds the unsigned Debug app with local packages and creates the required disposable pairs. Do not run the adopter checkout or switch revisions.

Confirm the build succeeded and both project folders exist under the printed fixtures path. A bare --shell-check now exits with status 2 if the fixture settings are missing. Without the fixture environment five security checks also skip. Run the engineering checks below in that shell. Stop if the network restriction is unavailable. The [localhost callback](testing.md#explicit-localhost-callback-check) requires a separately scoped network profile and is expected to skip here.

```bash
for package in IntakeCore IntakePersistence IntakeSecurity DropboxIntegration; do
  sandbox-exec -p "$profile" swift test --disable-sandbox \
    --package-path "Packages/$package" --scratch-path "$work/$package"
done
sandbox-exec -p "$profile" bash Tests/Recovery/run.sh
sandbox-exec -p "$profile" "$app" --shell-check
```

The Debug check opens real windows, targets only its own windows for capture, and prints the private temporary capture directory. Expect “Shell checks passed” and a successful exit. It injects a fake login service and never changes login items. The check requires local window capture to be available. A busy lock, timeout, missing window, or failed check must return a nonzero exit status. Review the images privately. The Release configuration omits this harness. For optional interactive evaluation follow [demo mode](#using-the-sample-inbox) before [cleanup](getting-started.md#troubleshooting-and-cleanup). Demo history can persist separately in the sample ledger.

## Use the WsprryPi inbox

In **Settings → Projects → WsprryPi**, choose the folder that receives the original submissions. If Dropbox desktop synchronizes it, choose the local Incoming directory and make it available offline. **Show in Finder** reveals the selected folder. **Change Folder…** changes the source without moving any files. The first selection turns monitoring on. Existing installations reuse their folder, monitoring preference, history, and PIN namespace. No Dropbox connection or callback is required.

**Monitor for new submissions** watches for local filesystem changes. Closing the window keeps monitoring active. Pause or resume from the menu bar or Projects. Launch scans the configured folder once, then watches if enabled. Wake reconciles a monitored folder. **Check Now** (⌘R) scans once without changing the switch. If a folder moves or access fails, check permissions and select the correct folder again. Login launches stay in the menu bar. Choose **Open Support Inbox** (⌘1) or **View Activity** (⌘L).

### Reviewing submissions

The main window uses the same sidebar, table, and detail pane in live and demo modes. Switch between **Inbox** and **Archived** above the sidebar. Each project or status filters that mailbox. Badges count submissions before search. Select **All Projects** to clear the filter. Search includes the case, project, and status. Live search also includes the reference, name, callsign, and email. Click a column header to sort, use the arrow keys to compare rows, and drag the divider to resize the detail pane.

**Received** is when this Mac first saw the complete pair, which can be later than the upload. The contact card button beside refresh switches between the original case table and the sortable contact and reference columns. Selecting a row shows its recorded inspection summary without opening or decrypting any files. **Pending** means no completed inspection is recorded. **Needs Review** includes inspected pairs awaiting review. **Quarantine** indicates blocked inspection. **Resolved** means the maintainer marked an inspected submission as finished. Select **Actions → Mark as Resolved** in Needs Review or **Actions → Reopen** in Resolved. Both commands are also available by right-clicking the selected row. Pending and Quarantine have no manual status controls. Archiving changes the mailbox independently of inspection status. The live QRSSMac entry opens manual import guidance. Imported files open in the inspector and do not populate the monitored list.

A row appears when both matching files are readable locally. The folder contains untrusted files. Select a row and choose **Inspect Submission…** (⌘Return), or double-click. Approve decryption separately. Issue rows link to GitHub. Private rows gain contact details after the app validates a PIN redemption and matches a local record. Manage [invitations](invitations.md) under **Settings → PINs** on provisioned Macs. Folder checks never query PIN or grant history. **Actions → Copy Link** copies a local file URL to the encrypted original. **Archive** moves the row to **Archived** and saves both files privately. **Restore to Inbox** moves it back when both originals are available. Neither action changes the originals. See [file actions and recovery](maintenance.md#submission-actions-on-this-mac). Manual QRSSMac import remains available.

### New packet alerts

In **Settings → General**, turn on **Notify me of new packets** and allow notifications when macOS asks. This starts no check and leaves monitoring unchanged. Alerts default to off. Check **System Settings → Notifications → Support Inbox**, the alert style, and Focus if banners are missing. Return to the app to refresh permission status. Always check the inbox itself. An alert means a locally available pair is available for manual review. All content remains untrusted and still requires the normal inspection and decryption checks.

The first completed check for each reader silently records a baseline, even if empty. Later completed checks can request one alert for all newly observed issue and PIN pairs together. Local events are batched. Sleep, sync delays, pauses, and incomplete pairs can delay alerts. A check after restart can detect arrivals during downtime. Closing the window leaves alerts active while monitoring runs. Disabled or blocked checks still record arrivals. Enabling alerts never replays them.

The app keeps local pair UUIDs in **Application Support/Support Inbox Alerts**, separately for each reader namespace. Unchanged pairs keep their handles across reconciliation and relaunch. Reordering or temporarily omitting a handle does not make it new. Replacement files or rebuilding the reader inventory can assign fresh handles even at the same name. History grows with distinct handles and remains with local data after pausing. Removing this history when clearing local app data or encountering unreadable JSON causes a silent baseline on the next complete check. Storage errors suppress the batch and keep observations in memory for this session. A restart before successful persistence can lose that protection. Quitting after recording, pending permission, system suppression, or a failed request can mean a missed alert. There is no delivery retry.

### Owner-only macOS presentation check

Use an isolated macOS test account and a notification-capable local Debug build with no reader configuration, credentials, or real submissions. In a disposable development copy, replace only the live launch call to `dropbox.prepareBeta()` in Application.swift with a local harness. Keep the normal notification adapter. Create a temporary UserDefaults suite with `WsprryPiBetaReader` set to `["account": "synthetic"]`, construct a retained non-demo DropboxStatus with that suite and a temporary root, and share the app’s PacketAlerts instance with it. Set its DEBUG `simulatedCheck` to return `(.review, rows)` and call its `prepareBeta()`. Use a main-actor task to call `checkBeta()` with empty rows once, then at one-minute intervals append a fresh `DirectCandidate.synthetic(stem: "42-issue")` and call `checkBeta()` again. Keep this harness out of the shipping tree. Do not use demo or shell-check for OS presentation.

Launch normally and verify silent startup and baseline. Enable the switch, check the permission prompt, and test denial and returning from System Settings after granting alerts. Observe separate intervals with the app active, another app active, and the inbox closed. Expect one generic banner per authorized batch when system policy allows, no focus change on arrival, and ordinary activation without opening a packet on click. Repeat with two additions in one interval for plural wording. Disable and re-enable to verify no replay. Quit and discard the test account and disposable copy.

## Check the Dropbox simulation

The Debug shell check bypasses real configuration. It watches a temporary folder, exercises real local creation, modification, and deletion, then checks the UI against synthetic samples. The old reader settings are used only to locate existing local records and PIN credentials.

In [demo mode](#using-the-sample-inbox), open **Settings → Simulation** and select **Check Samples Now**. Expect one downloaded WsprryPi pair and one unmatched QRSSMac receipt. Repeat to check idempotence. Review the [client and storage boundaries](dropbox-integration.md) and [network-denied package tests](testing.md#dropbox-simulation). No login, account, or synced folder is required.

## Inspect a local submission

This window handles the built-in formats. For a standard project use [project-specific ZIP or pair import](development/phase-16-offline.md#onboard-and-review).

Open **Import Submission…** (⌘O) from the menu bar or use the inbox import button. **Show Inspection** (⌘2) brings the separate window forward. The six example cases, background checks, activity, and sample storage display stay independent of actual imports. Only select material you intend to keep locally.

- **Legacy QRSSMac** — Select one ordinary diagnostic ZIP. No account, key, or network is required. The label **Manual import · Unencrypted legacy ZIP** remains visible after structural inspection and repeated imports.
- **Encrypted pair** — Select the binary .age file and matching .receipt.json together. Choose the expected project independently, then check the project and case before approving decryption. WsprryPi accepts the browser stem plus .receipt.json or the SSH encrypted filename plus .receipt.json. QRSSMac uses the latter convention. Manual pairs have no authenticated declaration. A successful inspection cannot establish reporter identity.
- **Review** — Check collection mode and warnings. Application-only means Runtime was omitted. Partial means Runtime export failed. Select an inventory row for a bounded plain-text preview. The footer identifies the unencrypted archive by SHA-256. Images, executables, and unsupported content are never opened. Closing the window cancels outstanding inspection and clears the in-memory report. Reimport to inspect again.
- **Recovery** — A structural rejection blocks that local submission from further processing. Preserve the original and request a corrected export. Missing configuration, canceled approval, and credential failures require separate attention. No review decision deletes anything.

The [private store](data-model.md) retains a copy of each admitted ZIP or encrypted file under `~/Library/Application Support/Support Inbox/`. Keep the source receipt with the original. The app does not write beside the selected file. Archive members and previews stay in memory. A legacy ZIP can contain sensitive unencrypted data. Use FileVault and private backups. The default budget is 512 MiB with a 1 GiB free-space reserve. When capacity is exhausted, preserve the store and stop importing. There is no automatic cleanup.

### Encrypted development configuration

Use an independently trusted installation of age and a separately verified binary digest. In the development app’s preferences domain, `InspectionAgePath` is the absolute executable path, `InspectionAgeSHA256` is the approved lowercase SHA-256, and `WsprryPiInspectionKeys` and `QRSSMacInspectionKeys` are arrays of approved recipient labels. These preferences contain no private material. Never derive approval from incoming metadata. See [identity handling](cryptographic-validation.md) for the required single native identity line. The noninteractive development reader looks up a data-protection Keychain generic password with service `Support Inbox.age.development` and account `<lowercase project ID>:<approved label>`. Keep separate identities per project. The unsigned build and automated tests do not provision credentials or establish signed Keychain access. Tests inject disposable identities. Leave encrypted import unconfigured when those prerequisites are unavailable.

## Using the sample inbox

Quit Support Inbox first. From the build session, run `open "$work/Derived/Build/Products/Debug/Support Inbox.app" --args --demo`. Quit and launch normally to return to live mode. Demo disables real imports, login changes, account access, and PIN management. It opens Needs Review. Archive, Restore, Mark as Resolved, and Reopen affect only synthetic rows for the current demo session. Demo never offers live file actions. Select a project or status, sort by column headers, and search the current set by case, project, or status. Arrow between selected rows to compare explanations and check results. Hash mismatches stay in Quarantine. The ordinary ZIP sample retains its unverified label.

Use the menu bar to open the inbox (⌘1), check samples (⌘R), pause or resume automatic checks, view activity (⌘L), open settings (⌘,), or quit (⌘Q). Shortcuts apply while the app has focus. Closing the window with ⌘W leaves monitoring active. A manual check remains available while automatic checks are paused.

In live mode only, **Launch at login changes the Mac’s real login items.** Leave it off for routine testing. The control reflects ServiceManagement status and may require approval in System Settings. A login-item launch is intended to open only the menu bar. A stable installation and an actual login cycle need separate verification.

## Adapt the sample inbox to another project

This developer exercise edits the demo. For a real standard producer use [folder onboarding](getting-started.md#try-the-controls-with-disposable-files).

First run the unchanged build and checks above. This example adds a fictional project named Demo to a development copy. It exercises presentation only. The demo uses compiled sample definitions. Runtime project setup belongs to the separate local reader. Adding a presentation row leaves the two [local persistence profiles](data-model.md) unchanged. Keep the ledger markers synthetic and independent of the sample table. If you are adapting the architecture for a separate app, confirm permission to reuse code before copying it. The repository owner has not selected a general software license.

1. Add `demo = "Demo"` beside `qr` in [Folder](../Packages/IntakeCore/Sources/IntakeCore/Inbox.swift). The project filter compares the display string to `Submission.project`. Use the same enum value everywhere and keep project names distinct from status filters.
2. Add this entry to the array returned by [Samples.cases](../Packages/IntakeCore/Sources/InboxSamples/Samples.swift). Keep IDs unique across all sample projects because the table uses them for selection.

```swift
Submission("Demo 001", project: Folder.demo.rawValue, received: now.addingTimeInterval(-7200), outcome: .waiting),
```

3. In [InboxView](../App/Sources/Inbox.swift), add `case .demo: "folder"` to the symbol switch and include `.demo` in the Projects filter array. In [Application.menuNeedsUpdate](../App/Sources/Application.swift), include `.demo` in the project loop. In the Projects tab of [Preferences](../App/Sources/Settings.swift), add `LabeledContent("Demo", value: "Synthetic only")`.
4. Add the following method to [InboxTests](../Packages/IntakeCore/Tests/IntakeCoreTests/InboxTests.swift). Rerun the package tests, rebuild, and run the Debug shell check. Open Demo and confirm that only Demo 001 appears. It should also appear in Pending. Needs Review should still contain three samples, and Demo should have zero cases for review in the menu.

```swift
@Test func demoFilter() {
    inbox.folder = .demo
    #expect(inbox.visible.map(\.id) == ["Demo 001"])
    #expect(inbox.selected?.outcome == .waiting)
}
```

To simulate delays or failures, supply a different `SampleSource` to the inbox initializer. The default prepare and storage methods support transient tests. The app uses [LocalSamples](../Packages/IntakeCore/Sources/InboxSamples/LocalSamples.swift) for durable markers. Its asynchronous `check()` returns no submissions. The rows come from the separate `items` argument. For another application built independently, keep the app delegate alive, retain one window per screen, share one model across windows and menus, and isolate the login service behind a test double. Use an independent bundle identifier, lock path, and logging subsystem.

### What a real producer still needs

Start with the [producer comparison](existing-project-integration.md) and [contract index](../Contracts/README.md). Document the native export format, consent, manifest, and failure modes. Specify a versioned receipt, project-specific recipient, trusted declaration binding, byte ceilings, and safe archive rules. Generate synthetic valid, malformed, and cross-project examples and compare them with the producing implementation. Preserve local export throughout. The sample outcomes are display values and provide no verification. Unrestricted public intake remains disabled pending [storage qualification](storage-abuse-prevention.md) and [Free-plan qualification](cloudflare-free-budget.md).

## Testing an encrypted producer

Read the [verification API and trust boundary](cryptographic-validation.md). Exercise the [offline launcher](../Tests/Contracts/README.md) with trusted local clones. The package tests include hash vectors and synthetic inspection checks. The launcher also compares producer bytes with the Swift parser and runs decryption through the actual local coordinator. Its [probe](../Tests/Contracts/CryptoProbe.swift) shows how to supply metadata and disposable identities. It intentionally constructs test commitments locally. A live integration must obtain them independently from the coordinator.

## Boundaries and review

[Application](../App/Sources/Application.swift) owns the status item, single-instance lock, windows, and fixed lifecycle log messages. [IntakeCore](../Packages/IntakeCore/Sources/IntakeCore/Inbox.swift) holds session-only presentation state. [InboxSamples](../Packages/IntakeCore/Sources/InboxSamples/Samples.swift) supplies six fictional cases and a cancellable two-second check. The sample inbox has a five-minute timer. External project discovery also reconciles every five minutes independently of event hints. Activity displays up to 50 entries. The [SQLite ledger](data-model.md) keeps up to 500 processing events and two unverified synthetic markers under `~/Library/Application Support/Support Inbox Samples/`. UI selections and pause state reset at launch. The Debug test uses a separate disposable store. The [inspection window](../App/Sources/Inspection.swift) uses a separate store and reviewer. Only the local [sample provider](dropbox-integration.md) is connected. No deletion service is available.

Review the [product context](../PRODUCT.md) and [native design](../DESIGN.md) with Impeccable. Inspect Needs Review at 1050 × 660 points, Quarantine and an empty search at 820 × 570, and the settings tabs. Check keyboard selection, the divider, menu commands during a check, resizing, both appearances, and text alongside status symbols. Review the captures at native and logical scale. Distinguish this from physical testing on different displays or a VoiceOver walkthrough.

# Support Inbox

**Personal use.** The maintainer does not distribute application binaries. Developers using the source must [build, sign, and install their own copy](docs/release-qualification.md#developer-responsibilities) and provision their own infrastructure and credentials.

**[Start here · Evaluate Support Inbox offline](docs/getting-started.md)** with two synthetic projects before connecting any live folder.

**All diagnostic content remains untrusted.** Support Inbox checks specific properties of an archive and shows selected plain text. Even a correctly encrypted, intact submission can contain fabricated or malicious diagnostics. See [ADR-028](docs/decisions/ADR-028.md).

Support Inbox is a native macOS menu bar utility for reviewing diagnostic submissions from WsprryPi, legacy QRSSMac exports, and producers using the [standard report profile](Contracts/Standard/README.md). QRSSMac online integration is deferred. The maintainer’s Mac can inspect local exports and decrypt configured encrypted pairs with explicit approval. The upload service must independently limit remote storage use while the Mac is offline.

## Current status

**[WsprryPi controlled beta is active](docs/phase-8-1-10-gate-j.md#activation-result).** Each valid open WsprryPi issue qualifies automatically for one submission. Use a one-time maintainer PIN for follow-ups or private contact. Local export remains available. The [invitation workflow](docs/invitations.md) requires a protocol 2 client. The legacy Dropbox File Request is closed.

Choose the WsprryPi Incoming folder in **Settings → Projects**. Support Inbox watches that local folder for matching receipts and encrypted files. If you use Dropbox, keep the folder available offline in Dropbox desktop. The Mac app needs no Dropbox login. Select a submission and choose **Inspect Submission…** to review it. See the [inbox guide](docs/development.md#use-the-wsprrypi-inbox) and [PIN workflow](docs/invitations.md).

Live and demo use the same sidebar, sortable table, and detail pane. Choose **Inbox** or **Archived**, filter by project or status, and select a row to see its recorded checks. The contact card button switches to name, callsign, email, and reference columns. [Read the inbox guide](docs/development.md#reviewing-submissions).

For legacy WsprryPi submissions, after inspection passes, choose **Actions → Mark as Resolved** to finish review or **Reopen** to return a resolved submission to Needs Review. Both work in Inbox and Archived. Pending and Quarantine are automatic.

**Actions → Copy Link** copies the original encrypted file’s `file://` URL for your notes. **Actions → Archive** moves the submission out of Inbox and saves a private copy without changing the originals. In **Archived**, choose **Actions → Restore to Inbox** to bring it back. [Learn how file links and archives differ](docs/maintenance.md#submission-actions-on-this-mac).

Use **Import Submission…** (⌘O) for [offline inspection](docs/development.md#inspect-a-local-submission). The separate window shows collection quality, inventory, and selected plain text. Legacy QRSSMac ZIPs have no external receipt. Encrypted WsprryPi and QRSSMac pairs require local configuration and separate approval. The [verification package](docs/cryptographic-validation.md) distinguishes manual pairs from independently declared submissions.

The [local coordinator](docs/data-model.md) persists synthetic jobs, file markers, and processing history. The [macOS demo](docs/development.md#using-the-sample-inbox) opens Needs Review with six synthetic cases across the inbox. The menu bar, search, settings, and simulated checks are available for local evaluation. The [contracts](Contracts/README.md) and [offline tests](Tests/Contracts/README.md) document and exercise synthetic submissions from both projects. The proposed architecture uses Cloudflare Workers Free for bounded upload coordination and Dropbox for temporary encrypted storage. The Mac can be offline during intake. The design preserves anonymous reporting, local export, and project-specific validation while targeting $0 additional recurring infrastructure expense.

For a new project, [configure a local folder and review the first case](docs/getting-started.md#try-the-controls-with-disposable-files) without rebuilding. The [sample integration](docs/development.md#adapt-the-sample-inbox-to-another-project) changes fictional demo rows only.

See the [documentation index](docs/README.md), [implementation plan](docs/implementation-plan.md), [architecture](docs/architecture.md), [threat model](docs/threat-model.md), [roadmap](ROADMAP.md), and [security guidance](SECURITY.md).

## Research handoff

The single-request streaming experiment exceeded the Cloudflare Free CPU budget. The [bounded session simulation](docs/upload-qualification.md) passed local checks. The simulation does not qualify unrestricted public intake. This repository contains engineering notes and an offline development lab. The WsprryPi controlled beta uses direct Dropbox links under the [approved exception](docs/decisions/ADR-020.md). Unrestricted public intake remains disabled. There is no public application release.

- [Producer contracts, security requirements, and recovery](docs/wsprrypi-qualification.md)
- [Benchmark methodology, results, and qualification gates](docs/qualification-evidence.md)
- [Sanitized local measurements](docs/local-qualification.csv)
- [Run the isolated qualification lab](Development/Qualification/README.md)
- [Source fingerprints and preservation decisions](docs/qualification-inventory.md)

The original experimental worktree is unnecessary for local qualification. No deployment or production activation is authorized.

## Development planning

Use the [implementation prompt](docs/development/implementation-prompt.md) with the complete plan for a separately authorized assignment. See the [roadmap](ROADMAP.md) for current phase numbers and status. Live Dropbox validation, Cloudflare deployment, and external benchmarks require separate authorization. See the [phase TODO list](TODO.md).

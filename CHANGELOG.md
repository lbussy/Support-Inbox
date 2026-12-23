# Support Inbox changelog

## Unreleased

- Added a [guide to automated support reports](docs/integrate-your-app.md), a Python client, and a Cloudflare Worker for developers using their own Dropbox App Folder. The client and Worker passed offline checks with simulated services.

- Added Mark as Resolved and Reopen to inspected submissions in Inbox and Archived. Pending and Quarantine remain automatic.

- Live and demo now share the original split inbox. Project and status counts, received dates, and inspection details reflect the selected mailbox. The live toolbar switches between case and contact columns.
- Delete in Archived now removes the private copy as well as matching originals, including support for deleting an orphaned private copy.
- Archive now hides submissions from Inbox across folder checks and restarts. Restore to Inbox reverses the move while keeping the private copy.
- Replaced Maintenance with Inbox and Archived. Copy Link now puts the encrypted original’s local file URL on the clipboard. Previously copied Support Inbox links still open matching submissions.

- Replaced Dropbox sign-in and five-minute polling in the Mac inbox with [local folder monitoring](docs/development.md#use-the-wsprrypi-inbox). Moved folder setup to Projects and the optional invitation tools to PINs.

- [Show in Finder and Delete](docs/maintenance.md#submission-actions-on-this-mac) now use the chosen local Incoming folder. Delete moves both originals to Trash after confirmation. Removed Dropbox cleanup authorization.

- Added [protocol 2 enforcement](docs/implementation-plan.md#option-b) for WsprryPi issue uploads. Incompatible requests fail before consuming an allowance or requesting Dropbox links. Issue access remains closed.

- Selected one Dropbox App Folder per project under [ADR-022](docs/decisions/ADR-022.md). Implemented app-relative paths, separate synthetic grants, namespace-bound checkpoints, and local v2 signed records. Live setup remains pending.

- Added a temporary loopback callback for Dropbox PKCE authorization and verified the redirect registration. Live account connection remains disabled in the sample app.

- Tested `/Project Support/` for earlier offline intake and qualification paths. Existing Dropbox folders and beta submissions remain untouched.

- Separated offline WsprryPi and QRSSMac coordinator deployments, partitioned capacity, and aligned Mac discovery with the shared Dropbox root.

- Added an offline experimental Worker, SQLite Durable Object adapter, synthetic pilot driver, and read-only verification harness.

- Added local upload coordination and capacity trials with SQLite reservations, operation fencing, uncertain-write recovery, and signed synthetic completion records. Public intake stays disabled.

- Added a read-only Dropbox client, PKCE and Keychain adapters, transactional discovery, bounded revision checks, interrupted download recovery, and simulated sync status in Accounts. Live accounts remain disconnected.

- Added a separate manual inspection window, bounded in-memory TAR.GZ and ZIP readers, project manifest checks, duplicate detection, local quarantine, and protection against cloud storage for working files.

- Added local cryptographic verification for WsprryPi v1 and the proposed QRSSMac receipt. Offline tests cover raw receipt binding, both file hashes, explicit age decryption, and failure containment.

- Added a private SQLite ledger for synthetic jobs, bounded retry and activity history, local storage accounting, and process interruption checks.

- Added a native macOS menu bar shell with a searchable sample inbox, settings, optional login launch, session activity, and local lifecycle tests.

- Defined diagnostic contracts, the proposed QRSSMac receipt, trust and recovery requirements, and an isolated synthetic comparison suite.

- Preserved the offline WsprryPi qualification lab, its upstream notice, sanitized measurements, and reproducibility instructions.
- Documented the proposed architecture, project compatibility boundaries, threat model, storage controls, and qualification gates.

No application release has been published from this project.

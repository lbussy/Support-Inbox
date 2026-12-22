# Local WsprryPi intake

## What runs

Use this page for the legacy WsprryPi Incoming folder only. Keep it separate from the [standard application parent](getting-started.md#try-the-controls-with-disposable-files). The latter has its own periodic discovery and per-project approval.

The [Mac inbox](development.md#use-the-wsprrypi-inbox) reads the project folder chosen by the maintainer. Dropbox desktop can synchronize the files independently. The Mac app does not use Dropbox OAuth, a Dropbox API client, or a periodic listing. Cloudflare continues to handle uploads. QRSSMac retains manual import.

## Discovery and recovery

The [folder monitor](../Packages/DropboxIntegration/Sources/DropboxIntegration/FolderMonitor.swift) uses FSEvents. A batch triggers a scan of the bound directory. Event paths never authorize file access. A change during a scan queues another pass. Check Now is a one-time scan. The watcher starts before an enabled startup scan.

The [local reader](../Packages/DropboxIntegration/Sources/DropboxIntegration/LocalIncoming.swift) considers direct children named with a positive issue number or `anonymous`, a hyphen, and the same lowercase UUID, followed by `.receipt.json` and `.tar.gz.age`. It checks directory identity, excludes links, aliases, online-only placeholders, ambiguous names, and invalid sizes, and verifies file identity around bounded reads. Keep the folder small. The reader accepts up to 1,024 eligible members and rejects listings above 16,384 names. Unrelated files and subdirectories are ignored.

The [discovery ledger](../Packages/DropboxIntegration/Sources/DropboxIntegration/Discovery.swift) reuses the existing inventory schema. The Dropbox-format content hash is calculated locally and does not authenticate the source. Matching paths, lengths, and hashes retain existing entries and links. Changed bytes create a new pair. A completed scan that observes a missing member can retire the current pair. Earlier records stay in local history. Saved pairs appear only in Archived unless restored and current. Restore records the placement on that exact pair in the local ledger. Older saved rows without a placement override default to Archived. A local listing cannot establish provider usage or sync completion.

A new installation needs no account identifiers. Existing installations use the previous configuration solely as the key for local history, alerts, and PIN credentials. Leave those settings intact. The app does not read or revoke old Dropbox tokens. Discovery makes no private copy of each file. Explicit archiving and inspection keep their own storage rules. See [file actions and recovery](maintenance.md#submission-actions-on-this-mac).

## Invitation readback

The [HTTPS transport](../Packages/DropboxIntegration/Sources/DropboxIntegration/Client.swift) permits only PIN creation, status, and revocation at the existing issuer. The first direct inspection of a private pair uses PIN status to verify the redemption unless a verified binding already exists. Both files remain untrusted. A missing or mismatched proof blocks private inspection. No background history request runs. See [PINs](invitations.md).

## Local OAuth callback

The earlier OAuth client and callback are now [test fixtures](../Packages/DropboxIntegration/Tests/DropboxIntegrationTests/LoopbackCallback.swift) for historical protocol checks. The shipping app has no callback listener. Historical registration and provider qualification records do not describe current Mac setup.

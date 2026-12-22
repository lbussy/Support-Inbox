# Local data model and recovery

[ADR-028](decisions/ADR-028.md) makes trust independent of workflow. New vaults reserve empty `Retained/` project directories. If an older `Verified/` tree exists, validate its ownership, permissions, and empty project directories in place. Unexpected files block inventory. Preserve them for investigation. No disposition promotes an archive into these directories.

## Scope and ownership

[Coordinator](../Packages/IntakePersistence/Sources/IntakePersistence/Coordinator.swift) is a Swift actor for one private root. A nonblocking directory lock excludes another cooperative owner. Its synchronous transactions contain no suspension points. The [database adapter](../Packages/IntakePersistence/Sources/IntakePersistence/Database.swift) uses system SQLite, bound values, foreign keys, full synchronization, a rollback journal, and strict tables. Only this module opens the database. No external database server or package download is required.

The app uses `~/Library/Application Support/Support Inbox Samples/` for isolated development. The Debug shell check supplies a fresh private temporary root. This sample ledger never records reporter text, file contents, filenames from a sender, keys, tokens, capabilities, or live account information. The two synthetic markers are four bytes each. [LocalSamples](../Packages/IntakeCore/Sources/InboxSamples/LocalSamples.swift) maps one immutable marker to each compiled project profile. Its keys are independent of the six fictional presentation rows and their illustrative checks.

## Manual imports

The manual store is independent of the sample ledger. For legacy imports, its two UUID columns encode the two halves of SHA-256 over the binary input digest followed by exact receipt bytes when supplied. The project and fixed local revision complete the key. Reopening the same input checks the stored bytes again. A check made against a local pair carries no provider authority. Keep the external receipt for reinspection. The ledger stores neither keys nor diagnostic text.

The [vault](../Packages/IntakePersistence/Sources/IntakePersistence/Vault.swift) requires a local volume and a direct Application Support child or local test storage under the system temporary roots. It checks resolved parents before creation, denies redirected ancestors and cloud paths including CloudStorage, Dropbox, OneDrive, and iCloud Drive, and rejects symbolic links at the store and staging directories. There is no fallback to the selected source directory. The app never unpacks members to a filesystem. Only original ZIPs or ciphertext are retained under opaque names. Quarantine marks the exact revision blocked in SQLite and keeps evidence in place. The reader refuses blocked records even after restart. No automatic promotion or deletion occurs.

## Verification working space

The [verifier](cryptographic-validation.md) opens a private regular file relative to the held Incoming directory only for a matching project, submission, revision, artifact, length, enabled profile, open disposition, and completed download. An approved decryption reserves one additional ciphertext length against the local budget and free-space floor. Staging creates an exclusive 0600 file and immediately unlinks it before writing. Its open descriptor survives only for the operation. The reservation counts toward usage until the descriptor closes, including failure and cancellation. Restart needs no durable scratch job. An interruption before unlink can leave an empty entry subject to existing reconciliation.

Verification results are scoped to the in-memory input revisions. Restart requires fresh verification and fresh approval. The ledger stays unchecked and no schema change, acceptance, or promotion occurs.

## Current schema

The current schema is **version 4**. Version 2 added page checkpoints, version 3 added retained evidence and maintenance journals, and version 4 added the standard project registry and case history. See the [ordered migrations](../Packages/IntakePersistence/Sources/IntakePersistence/Database.swift). Creation runs in a single immediate transaction. SQLite user_version and the ordered migration history must agree. A newer schema, unexpected nonempty unversioned database, broken integrity check, or failed step stops opening. Never reset a failed database automatically. Tests open a version 1 development store, verify that adding the table preserves project settings, and simulate a failed later change. No released data format is assumed.

| Table | Key and relationship | Contents |
|---|---|---|
| schema_migrations | version | Applied version and UTC epoch time |
| projects | id | Built-in and registered project identifiers and enablement |
| submissions | id, unique project + identity + revision | Project reference, declaration UUIDs, expected bytes, transport, verification, and disposition |
| processing_jobs | submission references submissions.id, unique active owner | One local acquisition job per revision with state, fencing token, failure count, and due time |
| artifacts | submission references submissions.id, unique name | Zero or one generated storage UUID and write phase |
| processing_events | id, submission references submissions.id | Fixed event vocabulary and UTC epoch time, capped at 500 globally |
| provider_cursors | project references projects.id | Synthetic monotonic page sequence in one test namespace |
| dropbox_pages | project references projects.id | Generation, read suspension, and a bounded Base64-encoded JSON inventory with namespace, root, cursor, file paths, provider IDs, revisions, lengths, hashes, and pair references |
| maintenance, retained, maintenance_operations | Project, submission, or operation token | Archive state, retained digests, and interrupted operations |
| installation, project_setup, pending_keys | Store, setup marker, or project | Installation identity, reference seeding, and incomplete grants |
| definitions, active_definitions, branding | Permanent project ID and revision where applicable | Retained definitions, active selection, and validated artwork |
| manual_originals, standard_cases, pair_conflicts | Submission and project bindings | Original digests, revision-specific outcomes, and conflicting deliveries |

The [Dropbox simulation](dropbox-integration.md) uses a separate private Application Support directory named `Support Inbox Dropbox Samples v4`. Its checkpoint contains sensitive metadata. Base64 supplies a storage representation without confidentiality. The ledger stores each receipt and ciphertext separately using the same job and private file controls. The checkpoint maps the pair to their local identities. Keep all tokens, private identities, file bodies, and diagnostics out of SQLite.

The [profiles](../Packages/IntakePersistence/Sources/IntakePersistence/Coordinator.swift) cap encrypted inputs at 25 MiB for WsprryPi TAR.GZ and provisionally 50 MiB for QRSSMac ZIP. The explicit offline import path alone permits historical WsprryPi ciphertext through 128 MiB. All paths share the same local storage budget. Production integration, persistent per-check results, retention, and cleanup require their own authorized phases. Neither the sequence nor the fixture UUIDs authenticate a declaration. See [trusted identity](../Contracts/Common/declaration.md) and [lifecycle](submission-lifecycle.md).

## Processing a fixture

1. Open a coordinator beneath a trusted local parent. Supply a project, identity UUID, positive local revision, artifact UUID, and expected length to `admit`. Exact current repeats return the same row. Reject conflicts and older revisions. A newer local revision fences prior work and retains prior files. A rejected new admission rolls back the entire transaction. A page of at most 256 entries and its sequence advance together through `ingest`. Disabled projects cannot advance their sequence, even on an empty page.
2. Use `dueJobs(for:)` for up to 128 eligible IDs per project. Claim a queued or due retry by ID. This reserves exclusive ownership, records a write intent, and enters downloading in one transaction. An opaque lease identifies the exact row and attempt. Claims and completions check durable state. A stale lease loses authority.
3. Call `finish` once with the declared number of bytes. The current API receives bounded Data and writes in chunks of at most 64 KiB. It does not implement a streaming provider download. On an error call `fail` with the same lease to reconcile before retrying. A successful finish moves a private file exclusively from Staging to Incoming and then records downloaded, present, and done together. Verification is constrained to unchecked. There is no promotion or acceptance API.
4. A failed attempt without bytes becomes eligible after 15, 30, and 60 seconds respectively. The fourth failure requires review. A due time is an eligibility boundary. The app revisits the two sample declarations on manual and scheduled checks. It restores processing history at startup and keeps session controls separate. The Storage tab shows the last successful usage snapshot. A blocked project cannot grant another project success or suppress its independent check.

## Interruption decisions

| Last durable evidence | Next open |
|---|---|
| Uncommitted database transaction | SQLite rolls it back. Repeating a committed declaration is idempotent. |
| Job queued or retry scheduled | Preserve eligibility time and failure count. |
| Running intent without either file | Invalidate the lease and schedule a bounded retry or review. |
| Partial or complete staged file, or move completed before database commit | Keep the bytes in place, record logical quarantine, and block further automatic processing. Never adopt based on length. |
| Completed job with missing, duplicated, or wrong-length evidence | Quarantine the record. Matching length alone still leaves verification unchecked. |
| Unmatched file | Count its bytes and preserve it for review. Reject unsafe paths and unexpected files in reserved directories. |
| Verification, decryption, or inspection interrupted | Keep the original, discard the transient result, require fresh approval for decryption, and recheck the exact inputs. No plaintext tree is promoted. |
| Future acknowledgment or remote cleanup | Unavailable. Preserve uncertainty and reconcile against the exact remote identity before any repeat. |

## Local limits and backup

[Vault](../Packages/IntakePersistence/Sources/IntakePersistence/Vault.swift) creates owner-only directories (0700) and files (0600) under the designated root. It rejects links and permissive files, checks open staging and incoming directory identities, uses descriptor-relative exclusive writes, and never replaces a destination. Keep the parent trusted and outside synchronization folders. Same-user compromise, hardware failure, and tampering with equal-length data remain outside the assurances of this layer.

Development defaults allow 128 outstanding jobs and 512 MiB of logical artifact bytes, with 1 GiB of free space held back. Charge actual managed files plus full queued, retrying, and running declarations. Partial files can be charged twice until reconciliation. Uncertainty reduces availability. Recheck before admission, claim, and writing. The database has a separate 32 MiB page limit. Allow extra space for SQLite journals, filesystem allocation, and backups. These are local safeguards, independent of [remote capacity](storage-abuse-prevention.md).

Use `backup(to:)` with a new private sibling root under an existing trusted parent. SQLite copies the database and checks integrity. The coordinator exclusively creates the destination directory and rejects existing paths and locations inside the active store. Current backups include metadata, both members of explicitly pinned archives, and eligible manual originals in that store. Preserve the original and all other files separately. See [maintenance recovery](maintenance.md). For a restore drill, use an isolated copy, reopen it with the same limits, and inspect snapshots, history, missing evidence, and outstanding bytes. Opening performs reconciliation and may change the copy. Treat backups as sensitive. Never use a restored database to clear remote liabilities. No automated restore, purge, or remote operation runs.

## Standard project recovery

1. Before upgrading, quit the app and preserve a private copy of each original store and matching vault. The pre-upgrade SQLite snapshot alone cannot recover the files. Do not open a migrated store with an older binary.
2. In Settings → Projects → Tools, choose **Back Up Manual Store…** and a new private location outside synchronized storage. Wait for confirmation. The [backup routine](../Packages/IntakePersistence/Sources/IntakePersistence/Coordinator.swift) checks lengths and digests, copies the database, changes the installation token, and clears setup and pending-key markers. Preserve the original if anything fails. Discard incomplete test destinations only after identifying them.
3. Reopen a copy in isolation with a compatible reader. There is no automatic restore or merge. Use the [synthetic restore exercise](getting-started.md#run-a-private-evaluation) to verify the procedure without replacing a live root. Confirm active definitions and history first. A blocked case stays blocked. A historical result does not imply the original is available.
4. Keep watchers paused. Recover the original project binding and separately authorized key access before monitoring. For encrypted reinspection supply the exact matching receipt and approve decryption again. If the source or key is missing, preserve the history and stop. Keep private identities, external receipts, local proposals, and synchronized sources under separate recovery arrangements. A backup does not grant provider or Keychain access.

[Tests and interruption checks](testing.md) cover the implemented guarantees.

# Proposed architecture

Support Inbox is intended to run on the maintainer’s Apple silicon Mac. The [research lab](../Development/Qualification/README.md) demonstrates isolated experiments. The [sample app](development.md) uses a [local SQLite coordinator](data-model.md) with synthetic inputs. The [separate inspector](archive-inspection.md) uses its own local ledger for manual imports. The [upload coordinator](upload-qualification.md) runs offline in Node and as a [local Worker with a SQLite Durable Object](phase-7-worker.md). Each [project deployment](decisions/ADR-019.md) has its own ledger and signing keys, independent of the Mac. Production intake remains future work.

The [App Folder decision](decisions/ADR-022.md) gives each project a separate Dropbox namespace on the same account. Within a project the Worker and Mac use separate grants on one registration. The [destination contract](../Contracts/Common/declaration.md#dropbox-destination-binding) binds the project and namespace even when relative paths match. The [local rehearsal](option-a.md) models separate registrations and grants with synthetic identities.

## From reporter to maintainer

| Owner | Responsibility | What crosses the boundary |
|---|---|---|
| WsprryPi or QRSSMac | Collect diagnostics, obtain consent, preserve local export, and encrypt new secure submissions | Ciphertext and a bounded project-specific receipt. Legacy ZIP files use manual import. |
| Cloudflare coordinator | Check eligibility, reserve capacity, control provider operations, and retain the authenticated declaration | Operation-scoped authority for the reporter and trusted submission metadata for the Mac |
| Qualified transfer mechanism | Enforce actual byte counts and exclusive offsets before commit | An exact object pair at a reserved location |
| Dropbox | Hold temporary objects while the Mac is offline | File identity, revision, provider digest, and bytes through outbound HTTPS |
| Support Inbox | Discover, reconcile, verify, decrypt with approval, inspect, and quarantine | Private local files and a per-check record for maintainer review |
| Maintainer | Decide acceptance, support action, resolution, and retention | Explicit decisions. Remote cleanup needs separate authority. |

The Mac needs no public listener. The [Dropbox client](dropbox-integration.md) requests read-only metadata and content access. The development app runs the local simulation. Persist each page with its cursor in a transaction. Bind downloads to provider identity and revision, enforce actual length, and invalidate stale results when metadata changes. Resume on restart, wake, or restored connectivity. Re-enumerate expired cursors without duplicate processing. A full backlog must stop new admissions safely.

## Qualification endpoint

[ADR-023](decisions/ADR-023.md) selects one temporary Cloudflare-provided HTTPS URL for WsprryPi qualification. Its Worker verifies a short-lived bearer token before accessing the coordinator. Gate E supports control probes and operator shutdown only. Separately authorized synthetic uploads must still pass all admission and storage controls. Production and the existing beta issuer remain independent.

## Application boundaries

The SwiftUI and AppKit shell owns the menu bar, inbox, settings, and optional login launch. Closing the window leaves monitoring available. Keep status accessible without color and avoid sensitive notification text. Use explicit interfaces for the coordinator, provider, Keychain, cryptographic operations, archive inspection, project profiles, persistence, retention, and alerts. Replace external dependencies with deterministic mocks in routine tests.

The local SQLite layer serializes schema setup, jobs, revision identities, and bounded activity history. The [verification package](cryptographic-validation.md) reports revision-specific cryptographic results in memory. Verification remains unchecked in the ledger. The independent UI examples illustrate future verification outcomes. Keep secrets in Keychain and diagnostic contents in restricted application storage outside synchronized folders. Reconcile interrupted downloads, temporary plaintext, and filesystem promotion against durable intent. Preserve ambiguous evidence. Bound jobs, disk, memory, and time independently.

## Trust and disposition

1. Discover and pair within a trusted project boundary. A download establishes local possession only.
2. Verify the exact receipt digest against the trusted declaration, validate the profile, and check ciphertext length, ordinary SHA-256, Dropbox content hash, and expected object identity.
3. Await explicit decryption approval. Use an approved project key and maintained age implementation. Require authenticated completion and original archive length and hash before structural inspection.
4. Inspect hostile content privately. A passing profile makes a submission ready for review. Only the maintainer may accept it. Manual legacy imports retain their unverified classification.
5. Review resolution and retention independently of remote cleanup. No successful transition implicitly deletes evidence.

See the [threat model](threat-model.md), [storage rules](storage-abuse-prevention.md), [source reconciliation](existing-project-integration.md), and [decisions](decisions/README.md).

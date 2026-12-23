# Support Inbox architecture

The [Mac app](development.md) reads local files. The active [WsprryPi controlled beta](archive/qualification/phase-8-1-10-gate-j.md#activation-result) admits eligible issues and one-time PINs at the service. The reporter uploads through short-lived direct links. Dropbox desktop synchronizes the pair to a maintainer-selected folder. The reader reconciles both files, checks the project-specific receipt and encrypted bytes, and asks before decrypting. See [live intake](dropbox-integration.md) and [retention](maintenance.md). QRSSMac online integration remains post-release.

For [standard projects](../Contracts/Standard/README.md), discovery lists immediate children of an approved parent. Setup binds one folder to one permanent ID. Definitions, static artwork, and key references have separate approval paths. A watcher admits complete encrypted pairs for later inspection. Manual import can work without a watcher. After approval, the reader checks the decrypted ZIP and its manifest under the pinned revision. Neither a matching receipt nor a valid manifest authenticates the sender. The [manual store](data-model.md#standard-project-recovery) preserves case outcomes and eligible originals. The demo, legacy reader, and manual store have separate ownership.

The [research lab](../Development/Qualification/README.md) and [bounded upload coordinator](archive/qualification/upload-qualification.md) describe separate experiments. The following end-to-end model is a design target. Direct beta links do not provide its hard transfer bounds or a trusted coordinator declaration to the local reader.

The [App Folder decision](decisions/ADR-022.md) separates server upload destinations. On the Mac the operator maps the WsprryPi project to the local arrival directory. Dropbox desktop owns synchronization.

## From reporter to maintainer

| Owner | Responsibility | What crosses the boundary |
|---|---|---|
| WsprryPi or QRSSMac | Collect diagnostics, obtain consent, preserve local export, and encrypt new secure submissions | Ciphertext and a bounded project-specific receipt. Legacy ZIP files use manual import. |
| Cloudflare coordinator | Check eligibility, reserve capacity, control provider operations, and retain the authenticated declaration | Operation-scoped authority for the reporter and trusted submission metadata for the Mac |
| Qualified transfer mechanism | Enforce actual byte counts and exclusive offsets before commit | An exact object pair at a reserved location |
| Dropbox | Hold uploads while the Mac is offline | The desktop sync client makes files available in the selected folder |
| Support Inbox | Discover, reconcile, verify, decrypt with approval, inspect, and quarantine | Private local files and a per-check record for maintainer review |
| Maintainer | Decide acceptance, support action, resolution, and retention | Explicit decisions. Remote cleanup needs separate authority. |

The [local reader](dropbox-integration.md) uses filesystem events, bounded reads, and local inventory reconciliation. The only API calls from the live reader concern PINs. No callback listener is installed. The old Dropbox transport survives only in tests.

## Qualification endpoint

Historical experiment only. For current service state and separately authorized rollback, consult the [Gate J record](archive/qualification/phase-8-1-10-gate-j.md#stop-and-rollback).

[ADR-023](decisions/ADR-023.md) selects one temporary Cloudflare-provided HTTPS URL for WsprryPi qualification. Its Worker verifies a short-lived bearer token before accessing the coordinator. Gate E supports control probes and operator shutdown only. Separately authorized synthetic uploads must still pass all admission and storage controls. Production and the existing beta issuer remain independent.

## Application boundaries

The SwiftUI and AppKit shell owns the menu bar, inbox, settings, and optional login launch. Closing the window leaves monitoring available. Keep status accessible without color and avoid sensitive notification text. Use explicit interfaces for the coordinator, provider, Keychain, cryptographic operations, archive inspection, project profiles, persistence, retention, and alerts. Replace external dependencies with deterministic mocks in routine tests.

The local SQLite layer serializes schema setup, jobs, revision identities, and bounded activity history. The [verification package](cryptographic-validation.md) reports revision-specific cryptographic results in memory. Synthetic possession records remain unverified. Standard cases persist bounded results independently of a fresh inspection. Keep secrets in Keychain and diagnostic contents in restricted application storage outside synchronized folders. Reconcile interrupted downloads, temporary plaintext, and filesystem promotion against durable intent. Preserve ambiguous evidence. Bound jobs, disk, memory, and time independently.

## Trust and disposition

The following sequence describes the trusted-declaration design. For local inputs use the applicable [contract](../Contracts/README.md). Never manufacture a declaration from a receipt.

1. Discover and pair within a trusted project boundary. A download establishes local possession only.
2. Verify the exact receipt digest against the trusted declaration, validate the profile, and check ciphertext length, ordinary SHA-256, Dropbox content hash, and expected object identity.
3. Await explicit decryption approval. Use an approved project key and maintained age implementation. Require authenticated completion and original archive length and hash before structural inspection.
4. Inspect hostile content privately. A passing profile makes a submission ready for review. Only the maintainer may accept it. Manual legacy imports retain their unverified classification.
5. Review resolution and retention independently of remote cleanup. No successful transition implicitly deletes evidence.

See the [threat model](threat-model.md), [storage rules](storage-abuse-prevention.md), [source reconciliation](existing-project-integration.md), and [decisions](decisions/README.md).

# Trusted submission identity

The WsprryPi reader also pairs flat `/Incoming/<issue>-<uuid>.tar.gz.age` and .receipt.json siblings by their common stem. The qualification root is /_Qualification/Incoming/. The UUID identifies a pair, not the receipt artifact. These pairs lack an authenticated declaration and remain for manual review. All local size and integrity checks still apply.

This is a logical contract for new encrypted submissions. The final authenticated channel or signed serialization remains open in [ADR-011](../../docs/decisions/ADR-011.md). The coordinator is authoritative for what was admitted. It does not establish reporter identity, benign intent, or archive safety.

## Immutable declaration

| Field group | Binding |
|---|---|
| Scope | The trusted configuration selects the issuer, storage namespace, project_id (wsprrypi or qrssmac), and receipt profile/version. Never let a receipt select an arbitrary validator or storage root. |
| Identity | The coordinator issues submission_id, proposed as 128 random bits encoded in 32 lowercase hex digits. The primary identity is issuer, project_id, and submission_id. Bind the exact case_id, artifact_id, key ID, and logical encrypted filename from the reviewed receipt. Case ID never grants access. |
| Integrity | Require encrypted_size, encrypted_sha256, receipt_size, and receipt_sha256 in bytes and lowercase SHA-256 hex. Preserve any independently declared Dropbox hashes for comparison. The receipt digest also binds the original archive assertions. |
| Storage | Reserve distinct exact provider destinations for the two roles, ciphertext and receipt, in the chosen namespace. Never derive authority from a client path. Preserve the logical-to-physical name mapping. |
| Lifetime | Bind authorized_at, expiration, allowed operations, and transfer policy. Use authoritative UTC time. A renewal may extend eligibility within policy but cannot mutate content commitments. |

An exact idempotent authorization replay may recover its existing outcome without allocating a second destination. A conflicting replay must fail closed. Reusing an artifact within a project requires comparison with the prior declaration before any new acceptance. Different projects never share deduplication authority, secrets, or keys. Bind opaque operation capabilities separately, with at least 256 random bits. Retain digests instead of raw bearer values. Do not expose provider credentials, session IDs, or authorization material in the receipt.

## Dropbox destination binding

Under [ADR-022](../../docs/decisions/ADR-022.md), trusted configuration maps `wsprrypi` and `qrssmac` to distinct App Folder registrations. Bind the issuer, project, environment, account, registration, and verified folder namespace to each declaration through an immutable, trusted namespace reference. Never embed bearer credentials. Resolve this binding before any provider operation. A path alone cannot establish project identity.

| Environment | API directory relative to the selected App Folder |
|---|---|
| Intake | `/Incoming/<submission-id>/` |
| Synthetic qualification | `/_Qualification/Incoming/<submission-id>/` |

Append the exact role filenames reserved by the coordinator. Never prepend `/Apps/`, a display name, or a project directory. Never accept a reporter-selected destination. Reject missing, stale, cross-project, cross-environment, or mismatched bindings even when paths, filenames, and submission IDs match. Partition grants, sessions, cursors, and local state by the same boundary and separate credential roles.

Preserve earlier declarations, receipt bytes, paths, and outstanding charges in their original namespaces. Never translate or replay them into the new folders. The previous shared-root fixtures and records remain historical.

### Local binding version 2

The offline coordinator signs `support-inbox.local.v2` records. For the local namespace reference, join the following nonempty printable ASCII fields in order with one NUL byte between fields and no trailing delimiter. Compute lowercase SHA-256 hex over the resulting bytes.

1. Literal `app-folder-v2`.
2. Project ID.
3. Environment (`intake` or `qualification`).
4. Registration client ID (synthetic `sample-<project-id>`).
5. Account ID (synthetic `offline`).
6. Folder identity (synthetic `sample-folder-<project-id>`).

The namespace is common to both roles. The local admission proof authenticates this namespace alongside the source binding, declaration digest, expiry, and nonce. A proof issued for another registration or environment must fail before reservation. Bind reader and writer access separately. The digest is an identifier, never an authorization proof. The independent issuer and signature checks still apply. Both pilot and extended trials use the qualification environment so the pilot ledger can carry forward. A record without this binding cannot resume. Keep its storage charge. This local version does not change producer formats or settle live declaration delivery.

## Authenticated completion

The immutable declaration is accompanied by a separately authenticated monotonic completion record for the same identity and declaration digest. Define the digest over the exact authenticated declaration bytes once the encoding is selected. At minimum distinguish pending, uncertain, committed, rejected, and expired. A committed pair requires both roles with exact namespace, path, provider file ID, revision, actual size, and provider content hash. No pending or conflicting attempt may be presented as complete. Never infer successful rollback from expiry.

The Mac must retrieve the binding independently of the untrusted pair or verify a signed assertion using a configured trust root. Validate issuer, audience, project, declaration binding, freshness, and replay order before relying on it. If any required evidence is unavailable, retain the pair without a trusted transport result. A later revision invalidates the affected result. Concurrent or stale completion events cannot duplicate promotion. Bind both exact receipt bytes and ciphertext even when a substituted pair is internally consistent.

The [Phase 7 local experiment](../../docs/archive/qualification/upload-qualification.md) adds a separate signed completion model with disposable keys. Its JSON representation has no production authority.

The [test doubles](../../Tests/Contracts/README.md) model an in-memory trust boundary. They provide no signature or production authentication. Open decisions include issuer discovery, authenticated representation, sequence and replay retention, key rotation, and the treatment of older pairs lacking declarations. See [lifecycle](../../docs/submission-lifecycle.md) and [cryptographic validation](../../docs/cryptographic-validation.md).

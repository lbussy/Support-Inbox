# Threat model

**Fabricated but valid submission.** An attacker can create a conforming archive, encrypt it for the correct recipient, and deliver it through an authorized channel. Treat even fully matching diagnostics as claims. Keep previews literal, bounded, and isolated under [ADR-028](decisions/ADR-028.md).

Assume an anonymous reporter controls the client, headers, hashes, archive, timing, and retry behavior. Consent belongs to the producer. Hash agreement establishes consistency only. The following controls span the implemented local workflow and future provider integration. The offline lab covers a subset under mocks.

| Compromised boundary | Potential impact | Prevention and recovery |
|---|---|---|
| Reporter device | Unauthorized disclosure, fabricated context, or flooding | Require review and explicit consent, preserve local fallback, limit authorizations, and suspend abusive grants. Treat case IDs as public. |
| Archive | Traversal, overwrite, parser failure, or exhaustion | Reject absolute paths, traversal, links, devices, aliases, duplicates, nested surprises, and malformed metadata. Enforce limits on actual output using memory-only member processing and descriptor-relative storage for originals. Stop, quarantine, and reconcile partial output. Never launch members or automatic previews. |
| Receipt | Altered fields, duplicate keys, project confusion, or replacement of both files | Bound input before parsing. Authenticate the independent declaration, hash raw bytes, and check schema, key, artifact, and project. Quarantine mismatches and invalidate stale decisions. |
| [Temporary qualification URL](decisions/ADR-023.md) | Rejected requests can exhaust Free-plan headroom. A stolen bearer can replay authorized probes during the window. | Require the exact HTTPS host and role token before object access. Reject bodies, extra paths, query credentials, and redirects. Limit successful probes to three, expire automatically, and isolate stop credentials. On unexpected traffic or leakage, disable the route independently, revoke secrets, and reconcile usage. |
| Coordinator | Unauthorized grants, storage exhaustion, or false declarations | Scope capabilities, serialize reservations, restrict destinations, and separate signing from decryption. Suspend intake, rotate exposed authority, and review affected records against independent evidence. A compromised declaration authority defeats that trust claim. |
| Dropbox registration | Swapped project grants, broad permissions, or compromised writer | Require [project App Folders](decisions/ADR-022.md), exact scopes, and trusted namespace binding. Stop on mismatch. Protect shared quota and account for modification or deletion anywhere inside the affected folder. |
| Dropbox | Missing, revised, or substituted objects and ambiguous writes | Encrypt before upload. Bind file IDs, revisions, and both hash algorithms. Pause affected work, reconcile exact destinations, retain liability, and preserve local evidence. |
| Support Inbox process | Corrupted state, unsafe promotion, or exposure through logs | Separate verification from disposition. Use transactional transitions, narrow permissions, bounded private logs, and recoverable backups. Isolate the host, restore known-good state, and revalidate before resuming. |
| Private identities | Decryption of historical ciphertext or unauthorized future access | Use separate project identities and protected Keychain access. Revoke or retire compromised material, rotate recipients, and assess past disclosure. Rotation cannot recover lost confidentiality. |
| Inspected plaintext | Exposure through synchronized folders, backups, screenshots, or mistaken cleanup | Restrict local access, review FileVault and backup scope, exclude sensitive notification details, and minimize retention. Contain affected copies and review access. Do not promise secure erasure on modern storage. |

## Residual risk and review

Rate limits cannot prevent all rejected requests from consuming shared capacity. Source pseudonyms may remain linkable. Receipt names and issue context can disclose private information even with encrypted payloads. Disable automatic external telemetry and crash submission by default. No automatic public posting or deletion.

Exercise replay, concurrent leases, dropped responses, compromised pair replacement, disk exhaustion, cancellation, malicious archives, and cleanup races before qualification. Review unresolved risks and fail closed when evidence is missing. See [security reporting](../SECURITY.md), [storage controls](storage-abuse-prevention.md), and the [test strategy](testing.md).

## Contract review cases

| Failure injected | Required decision | Evidence boundary |
|---|---|---|
| Substitute both files while retaining a plausible case | Compare exact receipt and ciphertext commitments to an independently authenticated declaration. Stop on any changed role, ID, or revision. | [In-memory comparison](../Tests/Contracts/README.md) exercises mismatches. Authentication, key revocation, and replay sequences remain open. |
| Submit valid hashes with a different project or recipient | Bind the project before parsing. Refuse cross-project key lookup or fallback. | Synthetic binding checks cover declarations. Production key isolation remains pending. |
| Misrepresent a partial collection as a complete success | Reconcile mode with attempted and succeeded flags. Preserve valid partial evidence with a warning. | Native mode fixtures and contradictory test records cover the contract. |
| Deliver plaintext from a failing decryptor or forge member sizes | Never release unauthenticated output. Bound actual processing and enforce destination safety. | [Cryptographic](cryptographic-validation.md) and [archive](archive-inspection.md) checks run locally against synthetic inputs. Process sandboxing remains open. |
| Interrupt a transfer, delete, or revision-bound download | Preserve liabilities and stale evidence until the exact operation is reconciled. | Mock accounting and revision checks cover the decision. Durable crash recovery and provider behavior remain pending. |

For every failure, distinguish the affected [verification result and disposition](submission-lifecycle.md). Treat synthetic test success as evidence only of the exercised boundary.

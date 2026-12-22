# Contract ownership and versioning

Select a project from trusted intake configuration before interpreting untrusted bytes. Require a known version for each boundary. Reject unknown or incompatible versions independently. Never infer a new format from a filename, bypass an existing validator, or silently fall back from encrypted to legacy handling.

| Authority | Contract | Status |
|---|---|---|
| WsprryPi producers and inspector | [Receipt v1 and inner diagnostic inventory](WsprryPi/receipt-v1.md) | Existing compatibility reference |
| QRSSMac GUI | [ZIP and internal manifest v1](QRSSMac/manifest-v1.md) | Existing compatibility reference |
| Future QRSSMac producer | [External v1 receipt](QRSSMac/receipt-v1.md) | Draft for synthetic testing |
| Future coordinator | [Trusted declaration and completion](Common/declaration.md) | Required bindings, authentication mechanism open |
| Standard producers | [ZIP, receipt, schemas, and synthetic examples](Standard/README.md) | Local project onboarding and monitored pairs |
| Support Inbox | [Lifecycle and classifications](../docs/submission-lifecycle.md) | See the [current implementation boundaries](../docs/architecture.md) |

Document any incompatible change with a new explicit version and compatibility decision before deployment. Review both writers and readers. Reconcile positive and negative examples through the [offline comparison](../Tests/Contracts/README.md). Keep the current WsprryPi bytes and QRSSMac internal manifest intact.

## Dropbox destinations

[ADR-022](../docs/decisions/ADR-022.md) selects distinct project App Folders. Apply the [destination binding](Common/declaration.md#dropbox-destination-binding) to new work. Version the changed storage binding explicitly before deployment. Never reinterpret a shared-root record as an App Folder record. Producer receipts and manifests remain unchanged. The [local v2 binding](Common/declaration.md#local-binding-version-2) supersedes the previous layout for synthetic work.

## Open decisions

- [ADR-011](../docs/decisions/ADR-011.md) requires a trusted declaration. Choose authenticated delivery, replay rules, key rotation, and offline freshness. Historical evidence without a trusted binding remains distinguishable.
- [ADR-012](../docs/decisions/ADR-012.md) requires producer review of proposed receipt fields, version syntax, identifier and key policy, and the provisional size ceiling.
- [ADR-009](../docs/decisions/ADR-009.md) and [ADR-014](../docs/decisions/ADR-014.md) cover maintained age integration, isolation, metadata allowlists, and measured resource budgets. See [cryptographic checks](../docs/cryptographic-validation.md) and [archive safeguards](../docs/archive-inspection.md).
- [ADR-010](../docs/decisions/ADR-010.md) and [ADR-013](../docs/decisions/ADR-013.md) require separate evidence for same-project writer and reader visibility, cross-project isolation, prefix mapping, storage liability, and provider recovery. See [remote accounting](../docs/storage-abuse-prevention.md).

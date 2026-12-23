# Existing project integration

This review compares maintained sources with the [historical handoff](archive/qualification/wsprrypi-qualification.md) and [original fingerprints](archive/qualification/qualification-inventory.md). Paths below are relative to the named repository. Production behavior comes from the reviewed source, with no live account inspection.

## Current compatibility pins

Phase 8.2 uses WsprryPi `677bc9eb99c2efb4994895798a7de62bbe550c9f` for the [contract tests](../Tests/Contracts/README.md), [direct uploader](../Services/Cloudflare/test-direct.sh), and [synthetic delivery preparation](../Development/SyntheticDelivery/prepare.sh). Both SSH command variants rebuilt offline from this revision on branch `devel` match the WsprryPi-Docs download pin `ea58d6eaf004c111b9f368dbdc32a85c5634e0a80e5644b4bd5a9948a93700a7`. QRSSMac remains at the revision below. The original research lab and historical results retain their original inputs.

## Provenance

| Source | Reviewed branch and revision | Working-copy assessment |
|---|---|---|
| Support Inbox before Phase 0 edits | main at `8ff2bf9d6f3225baa8531dd324d505157c8be6dbebb8d7d8eb0838aee68daf94` | Clean. The independent lab and documentation were already tracked. |
| WsprryPi | devel at `69cc39dec7efee8e18c6ad6a4e6a35b23168ce43` | Matches the experimental base. No reviewed producer or validator source differed. Unrelated untracked documents excluded. |
| QRSSMac | main at `4bc7945c639a60fa1594f12f703729173a7420d1` | Reviewed product files matched HEAD. Local AGENTS.md differed, with SHA-256 `9cb32c5dc77f3da486242c72f9405072e8c54e58a387e066939969a8fb1cfba6`. No private context was imported. |

The former WsprryPi qualification worktree was absent. Its two prompts, lab reports, ignored run records, and code are accounted for in the inventory. The [validated snapshot](../Development/Qualification/validated-source.sha256) covers the adapted lab. Original raw experiments were not independently rechecked in Phase 0. The preserved comparison and [evidence](archive/qualification/qualification-evidence.md) distinguish local runs, the failed deployed screen, and conversation-only estimates.

## WsprryPi

- `WsprryPi-UI/data/maintenance.js` distinguishes downloading the encrypted artifact and receipt from uploading. `src/support_bundle_private_artifact.cpp` writes ordered indented JSON with a final newline. `support/dropbox-issuer/client.py` uses spaced JSON plus newline. Preserve both byte sequences and the exact 14-field contract described in the [v1 checklist](archive/qualification/wsprrypi-qualification.md). A valid receipt does not prove transfer.
- `support/dropbox-issuer/README.md`, `worker.mjs`, and `wrangler.jsonc` in that directory describe the existing manual issue allowance. The checked configuration has no open issues and eight daily grants. The Worker reserves counts and issues two 1,800-second links. Client hash checks cannot enforce remote capacity. Existing server-generated paths differ from the proposed layout. Preserve a verified mapping rather than trusting the reported filename.
- `scripts/maintainer/inspect_received_support_bundle.py` requires strict receipt keys, a 16 KiB envelope, 64 MiB archive ceiling, and 128 MiB encrypted ceiling. The proposed 25 MiB admission cap and lab size relationship are separate restrictions. The C++ writer checks the key prefix while the inspector requires a year-month shape. Timestamp shape alone cannot establish a valid calendar date. A non-null receipt issue must agree with the archived context. Preserve these distinctions in differential cases.
- Preserve the existing signed browser route and independent SSH workflow until separately authorized integration. A trusted independent declaration is a new requirement. Historical pairs lacking one cannot receive that assurance retroactively. Define their eligible disposition before enabling automated promotion.

## QRSSMac

- `docs/diagnostic-bundles.md` and `docs/tester-support-guide.md` describe local export and operator reporting. Under `macos/QRSSMacSwiftApp/Sources/`, `DiagnosticManager.swift` retains useful evidence after Runtime failure. `DiagnosticBundleExport.swift` uses ditto with --keepParent. Both support-summary.txt and support-bundle-manifest.json are critical. Inspect actual native metadata before defining an allowlist.
- `SupportBundleManifest.swift` emits snake-case schema v1. `tests/support_bundle_manifest_tests.swift` covers full, app_only, and partial collection. Respect separate consent for screenshots and crash reports. No automated diagnostic encryption, external receipt, or Dropbox coordinator was identified in these paths. Preserve operator-managed transfers. Legacy ZIP import requires explicit action and persistent sender-integrity warnings.
- `MenuBarController.swift` uses NSStatusItem. `macos/QRSSMacSwiftApp/Agent/QRSSMacAgent.swift` uses accessory activation. `FtpCredentialBroker.swift` uses service and account identifiers in the data protection Keychain. These are implementation references only. Decide access policy separately for decryption keys and refresh tokens.

The [contract ownership guide](../Contracts/README.md) identifies Phase 1 work. The current review adds no producer changes, schema, or transport.

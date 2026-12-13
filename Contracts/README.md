# Contract ownership

Each producer owns its diagnostic format. Support Inbox owns profile selection, validation, and local dispositions. The future coordinator owns admission, byte accounting, and the authenticated declaration. Each boundary needs a separate version decision.

| Boundary | Existing evidence | Before implementation |
|---|---|---|
| WsprryPi | Receipt v1 and TAR.GZ manifest | Preserve exact producer bytes and compare strict outcomes with the Python inspector. |
| QRSSMac | Internal ZIP manifest v1 | Preserve collection modes. Define the future external receipt independently. |
| Shared transport | Proposed declaration | Establish authenticated access, immutable bindings, provider revisions, and recovery semantics. |

Use the [source review](../docs/existing-project-integration.md) and [decision register](../docs/decisions/README.md). Phase 1 must specify fields, limits, supported serializations, rejection rules, and version compatibility before coding. Do not infer support for an unknown version or redefine an existing schema silently.

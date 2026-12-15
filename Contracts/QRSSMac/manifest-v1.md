# QRSSMac native diagnostic ZIP v1

The reference is QRSSMac `4bc7945c639a60fa1594f12f703729173a7420d1`, especially SupportBundleManifest.swift, DiagnosticManager.swift, DiagnosticBundleExport.swift, and the support_bundle_manifest_tests.swift suite. See the [source review](../../docs/existing-project-integration.md).

The GUI runs ditto with -c -k --keepParent. Expect a parent directory with support-summary.txt and support-bundle-manifest.json. The parent name is not an identity. Validate actual contents and safe relative paths. Distinguish the GUI export from a standalone Runtime ZIP. The latter cannot claim this profile solely by extension.

## Producer fields

The version 1 encoder emits pretty, sorted, snake-case UTF-8 JSON without escaping slashes. Optional Swift values that are nil are omitted. The following inventory describes producer output. Never silently assign a mode or version to a missing field.

| Field | Meaning |
|---|---|
| schema_version | Integer 1 |
| bundle_mode | full, app_only, or partial |
| generated_at | ISO 8601 string from the native exporter |
| app_version | Application display version string |
| runtime_export | attempted and succeeded Booleans, optional termination_reason string and termination_status signed 32-bit integer |
| app_enrichment_succeeded | False when an app-owned artifact has status failed. Separate from Runtime success. |
| selected_configuration | selected, source_exists, and included Booleans, status, optional bundle_path and failure_reason strings |
| artifacts | Array sorted by owner and logical name. Each record requires logical_name string, owner (app or runtime), requirement (required or conditional), and status. Optional bundle_path and failure_reason strings. |

Status values are included, empty, partial, unavailable, skipped, failed, and timed_out. A path on a failed or skipped record may describe an intended file. Do not require it to exist. Treat included artifacts as inventory claims to verify. Respect the selected configuration outcome and separately consented screenshot and crash-report records. Preserve collection failure explanations privately. Avoid conflating artifact status partial with bundle mode partial.

| Mode | attempted | succeeded | Intake interpretation |
|---|---|---|---|
| full | true | true | Normal collection, still surface individual failures |
| app_only | false | false | Runtime omitted, explain skipped evidence |
| partial | true | false | Retain available evidence with a collection warning |

Unknown versions and modes are unsupported. Quarantine malformed manifests, duplicate keys, contradictory outcomes, or missing critical files. The [inspection profile](../../docs/archive-inspection.md) checks native paths, optional crash and screenshot records, and bounded AppleDouble metadata. The existing encoder is not a hostile-input validator.

Manual imports retain **Legacy submission — sender integrity unverified.** Local fingerprints enable duplicate checks only. Never watch public folders for ordinary ZIPs. The [external receipt proposal](receipt-v1.md) leaves this manifest unchanged.

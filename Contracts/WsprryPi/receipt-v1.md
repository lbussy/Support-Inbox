# WsprryPi receipt and diagnostic contract v1

The reference is WsprryPi `69cc39dec7efee8e18c6ad6a4e6a35b23168ce43`. Compare `src/support_bundle_private_artifact.cpp`, `support/dropbox-issuer/client.py`, and `scripts/maintainer/inspect_received_support_bundle.py` at this revision. See [existing paths](../../docs/existing-project-integration.md) and the [wire comparison](../../Tests/Contracts/README.md).

## External receipt

Accept at most 16,384 original bytes. Decode UTF-8 and require one JSON object with exactly the following 14 fields. Reject duplicate decoded keys including escape aliases, missing or additional fields, arrays in place of scalar values, and coercion. Integers exclude booleans and floats. Preserve bytes including whitespace and final LF. The C++ browser path writes two-space indented ordered JSON. The standalone SSH path uses spaced single-line JSON. Neither ordering nor reserialization is an integrity check. Compare the digest of the actual receipt against the [independent declaration](../Common/declaration.md).

| Field | Required reference constraint |
|---|---|
| schema_version | Integer 1 |
| project_id | Literal `wsprrypi` |
| case_id | Three groups of four characters separated by hyphens, alphabet `0123456789ABCDEFGHJKMNPQRSTVWXYZ` |
| artifact_id | 32 lowercase hexadecimal digits |
| created_at_utc | Fixed-width YYYY-MM-DDTHH:MM:SSZ with ASCII digits. The inspector checks shape only. |
| archive_filename | Printable ASCII basename of 1–255 characters ending in .tar.gz, without slash or backslash |
| archive_size | Positive integer through 67,108,864 bytes |
| archive_sha256 | 64 lowercase hexadecimal digits over original TAR.GZ bytes |
| encrypted_filename | Exactly `wsprrypi-support-{case_id}-{artifact_id}.tar.gz.age` with both IDs substituted |
| encrypted_size | Positive integer through 134,217,728 bytes |
| encrypted_sha256 | 64 lowercase hexadecimal digits over the complete age ciphertext |
| bundle_encryption_key_id | Literal prefix `wsprrypi-bundle-` followed by four ASCII digits, hyphen, and two ASCII digits. Require an approved project mapping separately. |
| issue_url | Required even when null. Otherwise literal `https://github.com/WsprryPi/WsprryPi/issues/` and 1–10 ASCII digits starting at 1–9, without suffix. |
| upload_state | Literal `encrypted_artifact_downloaded`. No assurance of delivery. |

The inspector checks key name shape more strictly than the C++ writer's prefix test. The SSH workflow requires an issue. A private serialization fixture exercises the expression alone. A server-selected storage name can differ from the logical receipt filename. Bind each explicitly. Neither the lab’s archive-to-ciphertext size comparison nor the proposed 25 MiB online limit changes historical file compatibility.

## Inner diagnostic inventory

Require a single `bundle/manifest.json` and the [archive constraints](../../docs/archive-inspection.md). The top-level keys are exactly schema_version, contract_version, project_id, project_version, case_id, created_at_utc, collection_options, privacy_categories, support_context, collection_warnings, and files. Both versions equal 1. Bind project and case to the receipt. Require a 1–128 character project version, the same timestamp shape as above, and lists of strings for privacy categories and warnings.

- collection_options has precisely configuration_files_included, full_logs_included, and i2c_probe_requested, each Boolean.
- support_context contains only kind, issue_url, problem_description, and contact. For existing_github_issue require the canonical URL and null description and contact. For new_github_issue or no_github require a null URL and nonempty strings bounded to 4,096 and 512 characters respectively. A non-null receipt URL must match. A null receipt URL does not forbid an inner issue.
- files is a list of unique records containing only path, size, and sha256. Require safe relative paths, integer lengths from zero through 64 MiB, and lowercase SHA-256 hex. Match the complete regular-file inventory excluding the manifest exactly. Do not infer required filenames absent from the inspector.

The inner inspector uses equality with 1 for both versions, unlike the explicit integer guard on the receipt version. Record differences involving true or 1.0 as compatibility questions. Do not silently broaden the intended integer contract. Preserve the inspector’s failure distinctions in the [lifecycle](../../docs/submission-lifecycle.md).

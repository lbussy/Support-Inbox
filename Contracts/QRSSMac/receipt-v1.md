# Proposed QRSSMac encrypted receipt v1

This draft is for synthetic interoperability testing. No QRSSMac release is assumed to emit it. Preserve the [native manifest](manifest-v1.md) and local ZIP workflow. The owner has not approved this wire format or a final size ceiling.

## Serialization

Require a single UTF-8 JSON object without BOM, at most 16,384 bytes, containing exactly the following required keys. Reject duplicate names after unescaping, nonfinite numbers, invalid Unicode, and unexpected types. Do not coerce strings, floating-point values, or Booleans to integers. Permit JSON whitespace, including a terminal LF, and any key order. Hash the original bytes. Synthetic writers sort names, use a single spaced line, and append LF.

| Key | Value |
|---|---|
| schema | String `qrssmac.support.receipt` |
| schema_version | Integer 1 |
| project_id | String `qrssmac` |
| case_id | String of three hyphen-separated groups of four characters from `0123456789ABCDEFGHJKMNPQRSTVWXYZ`. Correlation only. |
| artifact_id | String of 32 lowercase hexadecimal digits, generated afresh for each new artifact |
| created_at_utc | Valid ASCII Gregorian UTC instant YYYY-MM-DDTHH:MM:SSZ at second precision, years 0001–9999, seconds 00–59 |
| app_version | String of 1–128 printable ASCII characters, matching the inner app_version |
| bundle_encryption_key_id | String `qrssmac-bundle-YYYY-MM` with four ASCII digits and month 01–12. Must map to an approved QRSSMac recipient. |
| archive_format | String `zip` |
| encrypted_filename | String `qrssmac-support-{case_id}-{artifact_id}.zip.age` using the exact IDs |
| encrypted_size | Integer bytes greater than archive_size and at most 52,428,800, provisionally |
| encrypted_sha256 | String of 64 lowercase hexadecimal digits over complete binary age ciphertext |
| archive_size | Positive integer byte count of the ZIP before encryption |
| archive_sha256 | String of 64 lowercase hexadecimal digits over that ZIP |

The receipt name is encrypted_filename followed by .receipt.json. Reject path components and any filename substitution. Distinguish receipt generation from collection time. Require matching project, key, case, artifact, sizes, hashes, and name wherever repeated. Only the coordinator selects destinations. The [declaration](../Common/declaration.md) binds exact receipt and provider objects independently. Never distribute the private key.

Before adoption, resolve version-string compatibility with actual display versions, identifier generation, recipient rotation, and the provisional size bound against representative synthetic bundles. Unknown versions cannot fall back to legacy import. See [ADR-012](../../docs/decisions/ADR-012.md).

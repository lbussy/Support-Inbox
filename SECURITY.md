# Security reporting

[ADR-028](docs/decisions/ADR-028.md) applies throughout the archive lifecycle. Treat every diagnostic file and claim as untrusted, including after successful decryption, inspection, and human review. Report any path that bypasses containment or opens a member in another application.

There is no supported public release. The [controlled WsprryPi beta](docs/archive/qualification/phase-8-1-10-gate-j.md#activation-result) is active. Never test a suspected problem against the live service or a real submission. Use [synthetic offline inputs](docs/getting-started.md). The [qualification lab](Development/Qualification/README.md) is experimental.

## Report privately

Use GitHub’s private vulnerability reporting option for this repository if available. Otherwise contact the maintainer through a verified private channel. If no channel is available, request a private reporting route without disclosing vulnerability details in public. Do not attach real bundles, credentials, paths, logs, identities, screenshots, or reusable upload links.

Provide the affected revision, component, expected and observed behavior, impact, and minimal synthetic reproduction. Identify any external effects already observed. Do not test against live accounts, submit third-party data, or exercise destructive operations.

## Maintainer response

Acknowledge privately, restrict access, and assess impact against the [threat model](docs/threat-model.md). Preserve sanitized evidence. Coordinate containment with the authorized account owner, including suspension and revocation if exposure is suspected. Never paste a secret into an issue to confirm it. Reproduce locally, add a regression case within authorized scope, verify remediation, and coordinate disclosure with the reporter. Publication and production changes require explicit approval.

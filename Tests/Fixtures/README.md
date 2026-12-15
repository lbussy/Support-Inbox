# Synthetic fixture policy

Generate cases outside the checkout in a private, disposable directory. Use fresh test-only keys, fictitious metadata, and deterministic nonsecret content where useful. Never derive fixtures from real submissions. Random encryption changes ciphertext fingerprints across runs.

Record generator revision, scenario, size, expected outcome, and sanitized digests. Include both WsprryPi receipt serializations, native QRSSMac modes, malformed counterparts, and the boundaries in Section 20 of the [plan](../../docs/implementation-plan.md). Keep valid and intentionally invalid cases distinguishable. Fail closed on network access.

Do not commit generated identities, encrypted collections, databases, run logs, or extracted files. Require explicit privacy, ownership, and provenance review for any narrowly scoped binary exception. The existing [research generator](../../Development/Qualification/README.md) belongs to the offline comparison. Keep only the generator sources and fixture policy in this directory.

## Generating the Phase 1 corpus

Use the [offline launcher](../Contracts/README.md). It invokes generate.py and ManifestFixture.swift through the test suite and reuses the existing WsprryPi fixture generator in a private temporary tree. The WsprryPi corpus includes issue and private cases, 25 MiB boundaries, and intentionally damaged variants. The QRSSMac corpus uses native producer types, three collection modes, a synthetic summary, and disposable encryption. It exercises the proposed receipt without changing the native ZIP format.

The size sweep emits bounded blocks rather than saving collections. Keep raw input sizes distinct from archive, extracted, and encrypted sizes. Archive attack samples are never extracted by this suite. Do not run the helpers directly against supplied user files.

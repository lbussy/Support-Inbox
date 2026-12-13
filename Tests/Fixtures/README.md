# Synthetic fixture policy

Generate cases outside the checkout in a private, disposable directory. Use fresh test-only keys, fictitious metadata, and deterministic nonsecret content where useful. Never derive fixtures from real submissions. Random encryption changes ciphertext fingerprints across runs.

Record generator revision, scenario, size, expected outcome, and sanitized digests. Include both WsprryPi receipt serializations, native QRSSMac modes, malformed counterparts, and the boundaries in Section 20 of the [plan](../../docs/implementation-plan.md). Keep valid and intentionally invalid cases distinguishable. Fail closed on network access.

Do not commit generated identities, encrypted collections, databases, run logs, or extracted files. Require explicit privacy, ownership, and provenance review for any narrowly scoped binary exception. The existing [research generator](../../Development/Qualification/README.md) belongs to the offline comparison. This directory defines policy only.

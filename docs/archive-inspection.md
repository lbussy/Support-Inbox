# Archive inspection requirements

Treat all members as hostile, including decrypted and manual imports. These are Phase 5 acceptance criteria. Fixture generation and native producer tests do not establish extractor safety.

## Before writing a member

- Verify format against the selected profile. Bound input, entry count, individual and total output, depth, component length, compression ratio, elapsed time, and free-disk reserve. Count actual bytes during processing independently of claimed sizes. Fail closed if a required limit is unavailable.
- Reject absolute paths, parent traversal, empty or dot components, malformed encodings, control characters, backslashes, unexpected roots, and duplicate or conflicting paths. Check Unicode-normalized and case-insensitive collisions and file versus directory conflicts before creation. Validate final effective names after extended metadata resolution.
- Permit only expected regular files and directories. Reject symlinks, hard links, device nodes, named pipes, special permissions, unsupported types, and unexpected nested archives. Detect truncated streams, conflicting ZIP directory and local records, inconsistent lengths, CRC failures, and corrupt TAR or gzip structures. Do not restore ownership, extended attributes, executable permissions, or resource forks from inputs.
- Use one extraction at a time, isolated private staging, descriptor-relative operations, no symlink following, and exclusive creation. Never overwrite files. Do not launch Finder, Quick Look, shell commands, or handlers on unverified content. Stop on timeout, cancellation, or disk pressure. Reconcile partial staging before any disposal.

## Profile-specific decisions

| Profile | Required checks | Open limits |
|---|---|---|
| [WsprryPi](../Contracts/WsprryPi/receipt-v1.md) | One bundle root, at most 4,096 TAR members, 2,048 listed files, 256 KiB manifest, 64 MiB per file, 256 MiB expanded, and exact manifest coverage. Preserve legitimate gzip padding. | Compare additional depth, ratio, and time controls against the inspector and synthetic corpus before implementation. |
| [QRSSMac](../Contracts/QRSSMac/manifest-v1.md) | One native parent, critical summary and manifest, consistent inventory, and collection-quality warnings. Treat macOS metadata separately from diagnostics. | Measure directory structure, metadata variants, entry sizes, expansion, and times. The provisional ciphertext ceiling does not set an expansion budget. |

Unrecognized metadata is held for review until explicitly classified. Preserve the distinction between a missing conditional artifact and a missing critical file. The native archive and archive parser remain separate trust boundaries. See [ADR-014](decisions/ADR-014.md) for the unresolved isolation method.

## Negative corpus

Include TAR and ZIP traversal, absolute and drive-prefixed names, Unicode and case collisions, duplicate paths, link chains, special nodes, embedded NUL, forged length, compression bombs, nested members, truncated trailers, duplicate manifest keys, inventory replacement, and interrupted promotion. A rejected archive must produce no escaped member, active content, overwrite, or promoted partial tree. Test independent resource ceilings and filesystem races in isolated staging before approval.

# Archive inspection

Treat all members as hostile, including decrypted and manual imports. [Manual inspection](development.md#inspect-a-local-submission) and the declared encrypted flow share one [serialized reader](../Packages/IntakeSecurity/Sources/IntakeSecurity/Inspection.swift). The reader expands members only in bounded process memory. It never constructs a member destination URL or extracted tree. A separate private [vault](data-model.md) retains submitted archive bytes, enforces capacity, and provides an anonymous ciphertext descriptor for age. Do not put staging, scratch space, or unzipped files in any sync folder, including Dropbox and OneDrive.

## Implemented limits

The table below covers the two built-in formats. New projects follow the stricter [standard report profile](../Contracts/Standard/README.md), with a maximum 8 MiB ZIP and 32 MiB expanded inventory. The standard review records inventory results rather than offering raw member access.

| Resource | Local ceiling |
|---|---|
| WsprryPi | Manual 128 MiB encrypted, 64 MiB TAR.GZ after decryption. The regular admission ceiling stays 25 MiB. |
| QRSSMac | Provisional 50 MiB ZIP or encrypted input. Require the encrypted size to exceed the original ZIP size. |
| Container | 4,096 entries, 2,048 regular diagnostic files including the manifest, 256 KiB manifest, 64 MiB per file, and 256 MiB total expanded member bytes |
| Paths | 16 components including parent, 255 UTF-8 bytes per component, and 1,024 bytes total |
| Expansion | System zlib in 64 KiB output units. At most 500 times consumed input per stream, with a 1 MiB floor for small streams. TAR framing and padding included in a separate 264 MiB stream limit. |
| Processing | One inspection at a time and a cooperative 30-second deadline. Decryption has a separate deadline. |
| Display | At most 16 KiB of source bytes per eligible text file and 2 MiB of source text across all previews. Control characters other than LF and tab are removed. |

These are defensive limits for the supported subset. The [tests](testing.md) exercise representative layouts and rejection paths. They do not establish a worst-case process memory measurement or compatibility with every historical exporter.

## Safety rules

- Verify format against the selected profile. Bound input, entry count, individual and total output, depth, component length, compression ratio, elapsed time, and free-disk reserve. Count actual bytes during processing independently of claimed sizes. Fail closed if a required limit is unavailable.
- Reject absolute paths, parent traversal, empty or dot components, malformed encodings, control characters, backslashes, unexpected roots, and duplicate or conflicting paths. Check Unicode-normalized and case-insensitive collisions and file versus directory conflicts before creation. Validate final effective names after extended metadata resolution.
- Permit only expected regular files and directories. Reject symlinks, hard links, device nodes, named pipes, special permissions, unsupported types, and unexpected nested archives. Detect truncated streams, conflicting ZIP directory and local records, DOS volume or device attributes, file entries marked as DOS directories, inconsistent lengths, CRC failures, and corrupt TAR or gzip structures. Do not restore ownership, extended attributes, executable permissions, or resource forks from inputs.
- Use one extraction at a time, isolated private staging, descriptor-relative operations, no symlink following, and exclusive creation. Never overwrite files. Do not launch Finder, Quick Look, shell commands, or handlers on any archive member, even after acceptance. Keep all previews bounded, literal, and selected by the maintainer under [ADR-028](decisions/ADR-028.md). Stop on timeout, cancellation, or disk pressure. Reconcile partial staging before any disposal.

## Profile-specific decisions

| Profile | Required checks | Implementation |
|---|---|---|
| [WsprryPi](../Contracts/WsprryPi/receipt-v1.md) | One bundle root, at most 4,096 TAR members, 2,048 listed files, 256 KiB manifest, 64 MiB per file, 256 MiB expanded, and exact manifest coverage. Preserve legitimate gzip padding. | [TAR reader](../Packages/IntakeSecurity/Sources/IntakeSecurity/ArchiveReader.swift) checks gzip integrity, header checksums, octal fields, regular entries, directories, alignment, and end markers. Accept one gzip stream with optional zero padding. Reject extended TAR directives, sparse and link entries, and unexplained suffixes. |
| [QRSSMac](../Contracts/QRSSMac/manifest-v1.md) | One native parent, critical summary and manifest, consistent inventory, and collection-quality warnings. Treat macOS metadata separately from diagnostics. | [ZIP reader](../Packages/IntakeSecurity/Sources/IntakeSecurity/ZipReader.swift) accepts single-disk stored and DEFLATE records in local order. Check names, flags, offsets, data descriptors, sizes, CRCs, and end records. Reject encryption, ZIP64, comments, and unrecognized extra fields. |

Unrecognized metadata is held for review until explicitly classified. Preserve the distinction between a missing conditional artifact and a missing critical file. The native archive and archive parser remain separate trust boundaries. The [manifest validators](../Packages/IntakeSecurity/Sources/IntakeSecurity/Manifest.swift) reject duplicate JSON keys and wrong types. WsprryPi requires strict integer versions, byte-exact inventory paths, matching hashes, case, and applicable issue URL. QRSSMac reconciles collection mode, Runtime exit details, enrichment, selected configuration, and artifact claims. Its reviewed paths include app fallbacks, companion launch evidence, an optional screenshot, and up to five crash reports. AppleDouble entries require a target and bounded header and record layout. Ignore their contents and never restore them.

Reject recognized nested archive signatures and filename suffixes. Opaque file content cannot be proven benign by signature checks. Do not recursively open it. The [isolation decision](decisions/ADR-014.md) describes residual process risk. An actor serializes work but cannot contain a native parser crash. Only the entered profile and validated inventory may generate a report. Failure blocks the stored revision and prevents previews.

## Negative corpus

Include TAR and ZIP traversal, absolute and drive-prefixed names, Unicode and case collisions, duplicate paths, link chains, special nodes, embedded NUL, forged length, compression bombs, nested members, truncated trailers, duplicate manifest keys, inventory replacement, and interrupted promotion. A rejected archive must produce no escaped member, active content, overwrite, or promoted partial tree. Test independent resource ceilings and filesystem races in isolated staging before approval.

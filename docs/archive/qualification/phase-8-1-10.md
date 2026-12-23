# Phase 8.1.10 · WsprryPi issue and PIN intake

[R19 Gates C, E, and F closed](phase-8-1-10-qualification-r19.md#accepted-closeout) with an owner-approved exception for the final 403. All three authorization workflows passed with simulated links. [Actual synthetic delivery](phase-8-1-10-delivery.md) passed Gates B, C, D and F. All three pairs verified through the local issuer. [Readiness assessment 1](phase-8-1-10-readiness.md#result) closed. The owner accepted [two controlled exceptions](../../decisions/ADR-027.md#controlled-activation-exceptions). [Gate J activated](phase-8-1-10-gate-j.md#activation-result) on 21 December 2026. Both production paths passed delivery and decryption.

**20 December 2026 · Gate B complete locally.** The [plan](../../implementation-plan.md#phase-8110--issue-and-pin-intake) and [ADR-027](../../decisions/ADR-027.md) govern this change. Base d5c2bb224e2e95aad9a9ec0e5e9f4f58f7272f3d5eb4cafd378330069d31c4d5 on main, with local changes. No deployment, production inspection, service configuration, or live submission. Keep the deployed issue map closed.

## Admission and recovery

The direct Worker defaults to the existing manual issue map and single active invitation. The approved production deployment selects ISSUE_MODE=automatic and PIN_LIMIT=5. ISSUE_MODE=closed stops issue grants independently. Presence of PINS_DISABLED blocks PIN creation and redemption. MODE=disabled stops both paths while retaining authenticated readback and revocation with valid policy and credentials. The template has no routes and stays disabled. Never enable a channel by editing producer policy or rebuilding a producer.

The automatic path checks Option B before querying the fixed GitHub issue URL without a token, redirects, or cached eligibility. One lookup per valid attempt, 512 KiB response ceiling, five seconds including time to the SQLite decision. Open locked issues qualify. Reject pull requests, closed issues, redirects, and identity mismatches. Outages and malformed responses fail closed without charging. A GitHub observation cannot be atomic with local admission. Public numbers can be consumed by others and lookup traffic can exhaust provider limits.

The existing direct-beta object serializes admission. Keep every positive issue count, including historical tests. A stable ID also fences renumbering after observation. Corrupt counters fail closed. On the first eligible automatic ledger transaction a durable marker prevents this version from reverting to manual issue allowances. For recovery select closed issue access and leave PINs available if appropriate. Do not restore an old binary with an open map. Before activation reconcile preexisting transfers, aliases and counters that predate stable ID tracking. No historical grant destinations are fabricated.

The transaction records the grant before any Dropbox request. Each stem fixes both Incoming paths. A failed link, timeout, shutdown, or lost response leaves the charge intact. Check the receipt and archive before replacement. Links already issued can outlive shutdown. PIN verifier uniqueness, 24-hour validity, shared failed-guess limits, case and artifact binding, and null issue URLs are unchanged. A PIN never spends the associated issue grant.

The additional reader-only POST /v1/invitations/grants takes a decimal string after, starting at "0". It returns rows ordered by seq with stem, issued milliseconds and nullable invitation UUID. Use the existing status credential. Pages contain up to 64 rows and exclude PINs, verifiers, links, and contact data. The Mac requires contiguous sequences and distinct bindings. An incomplete or oversized history fails explicitly after 64 pages. The append-only table must retain its sequence and rows. Review retention and capacity before reaching this limit.

## Mac

Use [Accounts](../../invitations.md#current-controlled-beta) with the existing management preference. The Mac saves opaque request IDs before creation, imports the previous last ID, retains uncertain requests, and rolls back a confirmed creation conflict. Review status before retrying. A local record can group many invitations and one optional issue. Grant history compares expected stems with observed metadata. Select all grants to see destinations without a local record. Inspection displays separate maintainer notes only after authenticated invitation correlation or direct issue validation and successful inspection. Multiple issue matches require manual review. Local annotations do not modify evidence.

Records are plaintext in a reader-specific Support Inbox Contacts directory under Application Support, with owner-only directory and file permissions, atomic replacement, binding validation, and stale-write checks. Protect the account and backups with disk encryption. Keep secrets out of notes. Clear fields and save to remove contact details. Disconnecting Dropbox does not erase records or backup copies. The book limits are 4,096 records, 8,192 IDs and 8 MiB encoded. Name, contact and notes accept 256, 512 and 4,096 UTF-8 bytes respectively.

Each reader check separately enumerates Incoming metadata from the verified folder, bounded to 128 pages and 8,192 files. The report counts current objects, including unexpected, oversized, rejected and unmatched entries, handling replacement, moves and deletions. A failed pass flags incomplete coverage. Last complete observations are timestamped in memory. Presence does not prove delivery or integrity. No account-space request, automatic remote deletion, storage reservation or freshness gate. This scan adds reader calls to qualify before rollout.

## Adversarial review and repairs

Self-review with synthetic regressions. The first SQLite test adapter delayed execution of schema statements and the initial Swift build lacked a module import. Corrected both and reran.

| Severity | Failure considered | Repair and final evidence |
|---|---|---|
| High | Concurrent redemption or issue replay after restart and policy change | Serialized charge, stable ID and existing count checks. Real workerd races and SQLite reopen passed. |
| High | Rollback to a higher manual allowance, corrupt count, or reused historical number | Persistent manual lockout after automatic admission, fail-closed counters and identity binding. Ledger regressions passed. |
| High | Shutdown during lookup, token acquisition or link creation, one link fails, or insert aborts | Object configuration and deadline checks, retained charge after admission, transactional rollback before admission. Cutover fault harness passed. |
| High | Forged or cross-account association | Validate consumed record and receipt, scope records by reader, reject swapped and damaged files. Binding and reopen tests passed. |
| Medium | History gaps, duplicate rows, or destinations hidden by record filtering | Bounded reader, strict sequence and binding checks, all-grants view. Scripted pagination tests passed. |
| Medium | Rejected metadata hides retained bytes, replay doubles totals | Independent scan. Oversized receipt and archive, duplicate, replacement, deletion, partial and malformed cases passed. |

Final reassessment found no remaining blocking Gate B finding. The exposure from direct links, public issue possession, distributed request volume, PIN guessing and service interruption remains. External provider limits, real account migration, Free-plan CPU, rollout and live shutdown require separate approvals. The owner already accepted residual storage risk.

## Reproduction and evidence

These commands describe the historical build. For current shell checks use the [engineering setup](../../development.md#build-and-run), which now requires disposable standard pairs.

Used Node 26.15.1, Wrangler 4.171.1, digest-checked workerd, age 1.4.0, Swift 6.4.4 and Xcode 27.3. All output used private temporary directories. From the checkout with work set to a private external directory, run the following.

```bash
# Phase 8.2 updated the launcher pin. The original run used 657852a1.
git -C ../WsprryPi show 677bc9eb99c2efb4994895798a7de62bbe550c9f:scripts/support_upload.py > "$work/producer.py"
bash Services/Cloudflare/test-direct.sh "$PWD/../WsprryPi/support/dropbox-issuer/node_modules" "$work/producer.py"
for package in IntakeSecurity IntakePersistence IntakeCore; do
    sandbox-exec -p '(version 1)(allow default)(deny network*)' swift test --disable-sandbox --package-path Packages/$package --scratch-path "$work/$package"
done
sandbox-exec -p '(version 1)(allow default)(deny network*)' bash Tests/Recovery/run.sh
for config in Debug Release; do
    xcodebuild -project "App/Support Inbox.xcodeproj" -scheme "Support Inbox" -configuration "$config" -derivedDataPath "$work/Derived" -disableAutomaticPackageResolution CODE_SIGNING_ALLOWED=NO build
done
"$work/Derived/Build/Products/Debug/Support Inbox.app/Contents/MacOS/Support Inbox" --shell-check
```

The network-denied Worker suite passed the pinned RC.2.4 shared helper, four synthetic age round trips via console approval and standalone file entry points, SQL transitions, signed policy, injected cutover faults, real workerd routing, grant history and 64 KiB and 25 MiB synthetic transfers. The transfer helper and Worker run in separate fixtures with captured wire bodies. No full Pi UI, standalone application, or live Dropbox round trip was run.

The [reader suite](../../testing.md#explicit-localhost-callback-check) passed 28 tests each in Debug and Release including the isolated localhost callback. Security passed 6, persistence 15 and core 7. All eight recovery points passed repeated verification. Both unsigned macOS builds and the Debug shell checks passed. Xcode reported unrelated simulator component mismatches. Reviewed the synthetic invitation editor captures at 510 × 560 light and 550 × 540 dark on a 2× display. Full keyboard navigation, real Keychain access, and a connected management session were not exercised.

# Testing and qualification strategy

Exercise [ADR-028](decisions/ADR-028.md) across all delivery paths. Check the warning and the named results independently in both appearances, including repeat imports, review, and restart. Verify reserved storage rejects unexpected files and links without altering evidence.

Use [Section 20 of the plan](implementation-plan.md) for the full size matrix, threat cases, metrics, and review loop. Select only checks permitted for the current assignment. Record revision, dirty inputs, toolchain, configuration, test population, and exclusions. Separate observed results from proposed tests.

## Scope and evidence

| Work | Required checks | Boundary |
|---|---|---|
| Phase 0 documentation | Reconcile all 20 starting files, 27 plan sections, 18 decision records, and 15 owner questions. Verify source revisions, evidence fingerprints, Markdown targets, whitespace, ignore behavior, and unchanged neighboring repositories. | Gate A. No lab execution, implementation, service setup, account access, or deployment. |
| Contracts and producers | Compare browser and SSH raw receipt bytes with the pinned writers and strict inspector. Check native QRSSMac parent layout, manifests, optional artifacts, and full, app_only, and partial modes. | Use [synthetic inputs](../Tests/Fixtures/README.md) and mock services that fail closed. Producer changes require Gates G and H respectively. |
| Local lifecycle | Unit and integration tests for state transitions, migrations, hash boundaries, decryption, archive validation, resource limits, duplicate events, and recovery after interruption. | Gate B within the selected phase. Keep all private output outside Git. |
| UI and performance | Measure idle and busy behavior, memory, disk, wake, and large inbox responsiveness. Review keyboard access, contrast, scaling, notifications, and both appearances using Impeccable. | Baseline before selecting thresholds. Simulate services first. |
| External qualification | Demonstrate actual provider limits, offset and deletion semantics, invocation telemetry, costs, and teardown. Separate sink and real-provider results. | Gates C through F and I as applicable. Never reuse historical approvals. |
| Personal installation | Isolated clean stores, upgrades, local signing continuity, sleep and wake, dependency review, performance, and recovery. | [ADR-016](decisions/ADR-016.md) excludes binary publication. No fresh macOS account is available. |

## Release candidate

Follow the [qualification procedure](release-qualification.md#reproduce-the-local-checks). Release rejects Debug-only probes with exit status 2. A Debug probe also requires one unambiguous mode and the three nonempty fixture settings. Verify test counts and completion messages before accepting a run.

## Standard project checks

Use the [offline evaluation](getting-started.md#run-a-private-evaluation) for fixture preparation, native onboarding, encrypted inspection, and rollback coverage. Verify that independentPairs actually ran. After the [engineering checks](development.md#build-and-run), keep the same shell, app, fixture environment, and network profile. Run the following before cleanup. The interruption probe simulates the Keychain grant in a private copy. Expect verify-grant and recheck-grant, followed by successful upgrades from schemas 1, 2, and 3. Missing fixture variables can omit coverage.

```bash
sandbox-exec -p "$profile" bash Tests/Recovery/phase16.sh
sandbox-exec -p "$profile" bash Tests/Recovery/upgrade.sh "$app"
```

See the [contract launcher](../Tests/Contracts/README.md) for separate producer compatibility checks. Keep active intake and real credentials outside these exercises.

## Native application foundation

Follow the [local build and shell checks](development.md). The package suite checks selection, search, cancellation, background checks, failures, and bounded history. The Debug app exercises a competing lock, keyboard selection, actual status-menu actions, completion with the window closed, reopening, pause and resume, activity, simulated login approval and failure, and termination. Inspect rendered output separately. Live registration and a real login are outside this synthetic check.

## Local persistence and recovery

Run the package suites and the [process interruption probe](../Tests/Recovery/run.sh) using the [development commands](development.md). Repeat the persistence suite with `swift test -c release --package-path Packages/IntakePersistence --scratch-path "$work/persistence"`. The probe compiles [a local helper](../Tests/Recovery/Interrupt.swift) with the actual persistence sources. It exits abruptly during a transaction, before and after a Dropbox checkpoint commits, after claiming, during writing, after file sync, after the exclusive move, and after final commit. Each child must return 86 at its designated checkpoint. Two subsequent processes must agree on recovery without another retry or duplicated artifact. An ordinary error or unexpected exit fails the probe.

The [persistence tests](../Packages/IntakePersistence/Tests/IntakePersistenceTests/CoordinatorTests.swift) exercise simulated upgrades, transaction rollback, concurrent admission, stale owners, capacity, SQLite page exhaustion, replaced directories, link rejection, and metadata backup. Do not fill the host drive or use real submissions. Process termination does not establish hardware power-loss behavior. The app smoke check uses a separate temporary ledger and confirms eight stored bytes after one completed check.

## Bounded upload simulation

Run all three [coordinator commands](../Services/Cloudflare/README.md) in the private, network-denied launchers. Compare the [recorded results](archive/qualification/upload-qualification.md) against the new run by project, unit size, exact byte counts, committed charges, and integrity. Timing varies. The [two-project Worker rehearsal](archive/qualification/option-a.md) must complete both controls and the three synthetic pilot sizes with read-only verification. The Node screen must complete 24 cases with 2,258 units. Never compare host process CPU directly to an invocation budget. Test lease loss and expiry, unknown provider outcomes, throttling, cancellation, wrong receipt bytes, quota exhaustion, and replaced revisions. Recheck the historical source manifest and both producer pins. Account inspection, deployment, and external benchmarking are separate gates.

## Dropbox simulation

Run the [discovery tests](../Packages/DropboxIntegration/Tests/DropboxIntegrationTests/DiscoveryTests.swift) and [scripted HTTP checks](../Packages/DropboxIntegration/Tests/DropboxIntegrationTests/ClientTests.swift) from the repository root. Use local synthetic data only. Stop if the network restriction cannot be applied.

```bash
set -e
work=$(mktemp -d /private/tmp/support-inbox-dropbox.XXXXXXXX)
for config in debug release; do
    sandbox-exec -p '(version 1)(allow default)(deny network*)' swift test --disable-sandbox \
        -c "$config" --package-path Packages/DropboxIntegration --scratch-path "$work/dropbox"
done
```

The outer process sandbox denies network access to SwiftPM and its children. Run local migration, partial arrival, replacement, archive recovery, unsafe-link, and multi-pair tests. The shell check uses FSEvents on synthetic files. Check the shared live and demo sidebar, keyboard selection, demo archive and restore, live inspection shortcut, and transient feedback with a stable table frame. Verify contact columns, search, project filters, and status counts in both mailboxes. Exercise Mark as Resolved and Reopen with filtered selections and archived copies. Verify that stale reports, replacements, Pending, and Quarantine cannot change another submission or bypass inspection. The local resolution test seeds a synthetic inspection record in a disposable store. It checks a private pasteboard, mutually exclusive Inbox and Archived rows across rescans and reader restarts, restoration, repeated archiving, replacement at the same path, archive persistence across relaunch, legacy URL routing after removal, and Archived in both appearances. The package tests exercise escaped paths, missing files, and stale selections. OAuth and provider tests below cover retired fixtures only. Check PKCE, scope, account, refresh, revocation, paginated restart, missing roots, expired cursors, repeated events, split-page moves, renames, hash and revision mismatches, interrupted downloads, and a scripted QRSSMac transfer through independent local verification. Use identical relative roots for two distinct App Folder registrations. Verify the [namespace vector](../Contracts/Common/declaration.md#local-binding-version-2), reject swapped credentials and foreign files before cursor advancement, reject cross-environment cursor reuse, and require an unknown aggregate for stale or missing reports. Run the process interruption probe as well. Review Projects captures in both appearances. No live OAuth flow, Keychain lookup, or provider qualification is implied.

### Explicit localhost callback check

The ordinary network-denied suite exercises parsing and skips the socket test. To test actual IPv4 and IPv6 returns, use the following separately scoped local check on macOS with port 53682 available. It permits only loopback traffic on that port. The synthetic browser sends fixture codes, a scripted exchange returns HTTP 400, and no real browser, account, Keychain, or token service is used.

```bash
set -eu
umask 077
work=$(mktemp -d /private/tmp/support-inbox-callback.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
export SUPPORT_TEST_LOOPBACK=1
for config in debug release; do
    sandbox-exec -p '(version 1)(allow default)(deny network*)(allow network-bind network-inbound (local ip "localhost:53682"))(allow network-outbound (remote ip "localhost:53682"))' swift test --disable-sandbox -c "$config" --package-path Packages/DropboxIntegration --scratch-path "$work/dropbox"
done
```

Confirm `syntheticBrowserReturn` runs in both builds. Check rejection of wrong state, provider denial, presentation failure, competing authorization and refresh attempts, port conflicts, cancellation, disconnect, timeout, and listener shutdown. Never substitute a live authorization URL.

## Cryptographic verification

Run [known answers](../Packages/IntakeSecurity/Tests/IntakeSecurityTests/Hashes.swift) in Debug and Release with an external scratch path. Compare ordinary SHA-256 and Dropbox hashes against Python hashlib for a nonuniform repeating pattern, empty input, one byte, 4 MiB boundaries, two blocks, a tail, and the project limits. Run the [sandboxed compatibility suite](../Tests/Contracts/README.md) for both projects. Confirm that corrupt-tag and truncation cases pass transport first, no plaintext reaches disk, scratch reservations are released without affecting pending downloads, and errors and test logs contain no identities. No credential retrieval, signing, or provider access is needed.

## Archive and manual review checks

Run the [offline launcher](../Tests/Contracts/README.md) and the [security package tests](../Packages/IntakeSecurity/Tests/IntakeSecurityTests/InspectionTests.swift). Check noncanonical aliases, path conflicts, counts, truncated headers, app-only and partial classification, optional metadata, malformed manifests, CRC and digest mismatches, duplicate and blocked imports, and cancellation. Check the [storage tests](../Packages/IntakePersistence/Tests/IntakePersistenceTests/CoordinatorTests.swift) for rejected cloud and redirected roots before creation. The synthetic folder names are under the private local test tree. Never target an actual cloud directory. No archive member is written by the inspection API.

Review the Debug shell captures of the empty window, inventory, selected preview, and blocked state. The test creates a synthetic ZIP with ditto under the local temporary root. Confirm the legacy warning remains visible beside successful inspection, no preview is selected initially, and closing clears the report.

## Adversarial acceptance

Test zero and one byte, 4 MiB boundaries, exact project caps and adjacent sizes, truncated streams, excessive suffixes, and compressible and incompressible inputs. Exercise simultaneous capability reuse, dropped final responses, stale leases, cursor resets, replaced pairs, missing identities, expired credentials, and disk exhaustion. Assert no promotion on a failed mandatory check, no execution or path escape, no duplicate commit, and no unaccounted remote liability. Review the [historical test matrix](archive/qualification/wsprrypi-qualification.md) before designing new cases.

For each assessment, compare all tasks and prohibitions with evidence. Record severity and correct confirmed findings within scope. Rerun affected checks, then repeat an independent full review against the original requirements. Perform at least two full reviews and continue until no actionable in-scope issues remain. Report failed, skipped, blocked, and unperformed checks separately. Do not mark an unmet requirement complete.

## Documentation checks

Review tracked diffs and untracked files separately. Inspect every repository-relative link outside fenced examples, including fragments. Check path spelling on a case-sensitive basis. Distinguish external URLs and historical source paths from portable internal links. Check UTF-8, final newlines, whitespace, and table structure. Ensure ignore rules exclude private samples without hiding source files or dependency locks. Verify the research snapshot using `shasum -a 256 -c validated-source.sha256` inside Development/Qualification. A matching checksum establishes byte identity only.

## Phase 1 contract baseline

Run the [offline contract checks](../Tests/Contracts/README.md) against pinned local clones. The suite compares both WsprryPi receipt writers, invokes the inspector, runs native QRSSMac manifest tests, checks all collection modes and the draft receipt, and exercises storage and declaration doubles. Test a missing reference by substituting a local repository without the pinned object. Require network denial followed by a nonzero Git failure before generated inputs are consumed.

The [submission lifecycle](submission-lifecycle.md) and [threat cases](threat-model.md) define expected outcomes for subsequent integration tests. No local mock run qualifies production transport, parser isolation, or application recovery.

## Pre-Phase 10 archive review

On 21 December 2026, local changes based on `09d5d62` passed 57 Swift tests across four packages, recovery checks, unsigned Debug and Release builds, and the offline contract launcher. Both projects passed 34 verification scenarios each. The launcher also compared 121 receipt cases, rejected 57 hostile archives, and checked the historical 27 MiB WsprryPi import.

Review separated delivery labels from completed checks. The direct Dropbox duplicate test requires fresh consent even after manual inspection. Structural inspection alone cannot claim encryption checks. Encrypted hostile archives reached quarantine. Both reserved directory layouts rejected unexpected content without removing it. A legacy symlink stopped inventory.

The initial accessibility assertion skipped SwiftUI nodes. After correcting traversal, the Debug shell found the full warning in the light inventory and dark selected preview. Visual review used the synthetic QRSSMac ZIP at 2×, including a 760 × 480 point preview. Encrypted paths used offline contract probes. No live provider, installed app, real submission, or interactive VoiceOver session was tested. For subsequent retention and restore coverage, see the [Phase 10 review](maintenance.md).

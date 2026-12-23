# Phase 17 documentation verification

## Baseline and scope

On 22 December 2026 the clean Support-Inbox checkout on main was at e233a339d8262b4fee9dd35671ae53ccada9414efd4ed884062b025fd4720f1e after the TODO-only status commit. This documents the development candidate from 34250ac. There is no distribution build. All subsequent work is local Markdown. Gate A covers documentation. The owner's Phase 17 assignment includes Gate B local builds and synthetic acceptance. No provider access, production change, signing, release, or Phase 18 exercise was requested.

Apple silicon, macOS 27.3 (26C62), Xcode 27.3 (27C47), Python 3.15.3, and age 1.4.0. Builds used the checked-in local packages with package updates disabled. Test commands and fixture generation ran with network denial. Each run used fresh external output. The commands below refer to the working documentation, which is newer than the pinned source.

## Reproduction and observations

| Procedure | Expected and observed |
|---|---|
| [Adopter evaluation](../../getting-started.md#run-a-private-evaluation) | Ran the build and evaluation in a clean local clone and replayed the complete Bash block including the detached checkout. Both builds and both shell runs passed. The simulated parent discovered Weather and Radio. The same filename remained isolated. Pending cases required approval. Reinspection succeeded with the matching receipt. Watchers stayed paused after restore. All 20 security tests passed in both runs, including 12 independentPairs cases. |
| [Review and recovery](../../development/phase-16-offline.md#onboard-and-review) | Checked the generated Weather detail, history, and local revision screenshots. The native shell confirmed selection, cancellation without activation, and separate local and folder hashes. The security tests exercised staged definitions, branding, rejected proposals, retained revisions, and offline recovery. See [test sources](../../../Packages/IntakeSecurity/Tests/IntakeSecurityTests/StandardReportTests.swift). |
| [Engineering baseline](../../development.md#build-and-run) | Used a separate clean local clone of the same SHA. Two complete runs with the corrected fixture setup passed. In each run, the unsigned app built, the four Debug packages reported 9, 25, 20, and 37 tests, and only syntheticBrowserReturn skipped under network denial. The recovery script verified 12 interruption points twice each. Both window checks passed without recurrence of the earlier assertion. |
| [Supplemental recovery](../../testing.md#standard-project-checks) | The simulated credential interruption and recheck passed. Fresh stores upgraded from schemas 1, 2, and 3. Each passed the native project checks and pre-upgrade snapshot assertion. |
| [Service boundary](../../README.md#deployment-status) | Compared the service and operator descriptions with the recorded activation and approval scope. No remote preflight or service request was performed. |

## Assessment and corrections

- The first engineering attempt stopped at the activation-policy assertion after closing the main window with Activity open. The cause was not established. A separate retry exposed a reproducible documentation omission. Without disposable pairs the external check can return before creating the temporary store that the shell subsequently moves. The previous instructions omitted fixture preparation and skipped five security tests. The [shell source](../../../App/Sources/ShellChecks.swift) is unchanged. Use the shared setup and run one window check at a time.
- Reconciled the schema, backup contents, local trust boundaries, and the difference between standard and built-in imports. Replaced two stale activation anchors, separated historical proposals from deployed beta policy, and preserved the decisions and qualification evidence.
- Compared the executable lines in each documented procedure with the scripts actually exercised. Checked Bash syntax, local Markdown destinations and heading fragments, public examples for private material, checkout cleanliness, and whitespace. The GitHub links describe the repository and support route. Remote availability was not tested.

## Limits

These are automated onboarding and recovery checks on one Mac. The optional independent operator exercise remains deferred under the [Phase 16 decisions](phase-16-assessment.md#closure-boundaries). The harness supplies test identities and approval. It does not qualify live Keychain prompts, real Dropbox sharing, or interactive privacy choices. Existing signed test evidence is separate. Provider changes, live checks, publication, and release qualification require their own authorization.

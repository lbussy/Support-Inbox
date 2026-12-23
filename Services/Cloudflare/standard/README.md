# Standard Report review and deployment

[Project](../../../README.md) / [Cloudflare services](../README.md) / Standard Report · [Historical evidence](../../../docs/archive/README.md)

For a developer adding automated uploads to their own app, the deployment directory is **`Services/Cloudflare/standard/`**. Start a first installation with the [complete walkthrough](../../../docs/integrate-your-app.md). For a review, follow the links below without signing in to any provider.

## Trace one submission

Use the [interface drawing](../../../docs/submission-flow.svg) to follow the same report UUID through these files.

| Interface | Start here | What to check |
|---|---|---|
| 01 · Reporter | [Report contract](../../../Contracts/Standard/README.md) → [report.py](report.py) | `export_report` creates the encrypted ZIP and receipt. `upload` sends the receipt first and retains the local pair on failure. |
| 02–04 · Authorization | [worker.mjs](worker.mjs) → [shared PIN generator](../src/invitations.mjs) | Follow `/pin` and `/admit` into `Inbox.fetch`. Check issue eligibility, PIN expiry, single use, and the atomic reservation. |
| 05 · Storage | [authorize.py](authorize.py) → [worker.mjs](worker.mjs) | Check the Dropbox grant, then trace `/unit` and `/finish`. Verify byte limits, offsets, and the handling of an uncertain write. The receipt goes into `/Reports` last. |
| 06–07 · Mac | [DropboxStatus.swift](../../../App/Sources/DropboxStatus.swift) → [Inspection.swift](../../../Packages/IntakeSecurity/Sources/IntakeSecurity/Inspection.swift) | Follow `scanParent`, `admitPair`, and `decrypt`. Confirm the project, matching receipt, and explicit approval. |

## Review the implementation

Read the [repository instructions](../../../AGENTS.md), [Phase 20 plan](../../../docs/development/phase-20-plan.md), and [acceptance criteria](../../../docs/development/phase-20-prompt.md#verify-and-report). Record the revision and working changes. The [offline commands](../README.md#standard-report-checks) run [Worker checks](test.mjs) and [client and authorization checks](test_report.py) against simulated services. The [Mac reader tests](../../../Packages/IntakeSecurity/Tests/IntakeSecurityTests/StandardReportTests.swift) exercise the receiving side. Report skipped checks separately from passes.

## Locate the deployment target

[wrangler.jsonc](wrangler.jsonc) selects [worker.mjs](worker.mjs), the `INBOX` binding, and the SQLite migration. Both upload switches ship off. The [beta template](../candidate.template.json) and [offline model](../src/worker.mjs) serve different purposes. Neither is the deployment entry point for this guide.

1. [Deploy disabled and verify the account and origin](../../../docs/integrate-your-app.md#2-deploy-a-disabled-worker-in-your-own-cloudflare-account).
2. [Connect Dropbox](../../../docs/integrate-your-app.md#3-connect-your-dropbox-account) and [enroll the project on the Mac](../../../docs/integrate-your-app.md#4-create-the-key-and-enroll-the-project).
3. [Configure issue and PIN uploads](../../../docs/integrate-your-app.md#5-authorize-uploads-and-send-your-first-test-report), [verify receipt and decryption](../../../docs/integrate-your-app.md#6-verify-the-automatic-delivery), and [connect the app](../../../docs/integrate-your-app.md#7-wire-your-apps-submit-action-to-the-same-endpoint).
4. [Verify failure recovery and shut down test intake](../../../docs/integrate-your-app.md#8-verify-failure-handling-and-shut-down-the-exercise).

Live provider setup, deployment, and qualification require separate authorization. Offline results alone cannot establish live delivery or Free-plan performance.

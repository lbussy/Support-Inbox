# Support Inbox repository instructions

**17 December 2026 · Owner decision for support submissions.** Do not check Dropbox account space, request a temporary quota grant, or require a fresh storage reading before opening intake, issuing invitations, or accepting submissions. This supersedes earlier preflight and admission instructions. Keep project limits and existing access controls. If Dropbox rejects a write, report the failure and preserve the local export.

## Before work

Read the owner's current request, [implementation plan](docs/implementation-plan.md), [execution prompt](docs/development/implementation-prompt.md), [roadmap](ROADMAP.md), relevant [decisions](docs/decisions/README.md), and any narrower instructions. Verify the actual checkout, branch, status including untracked files, and affected paths. Preserve existing work. Keep the product name **Support Inbox** and repository name **Support-Inbox**.

Identify the selected phase, applicable Section 21 gates, files in scope, exclusions, and permitted validation. A plan, roadmap, sample prompt, historical approval, or future-phase document never authorizes execution. Stop at the selected phase. Do not stage, commit, push, create a pull request, publish, or deploy without explicit authorization for that action. Do not choose a project license, signing identity, provider identity, or paid service for the owner.

For a new app or a Phase 20 review, start with the [Standard Report review map](Services/Cloudflare/standard/README.md). It links the source, offline checks, and deployment procedure. The existing authorization boundaries apply.

For historical claims, start with the [evidence archive](docs/archive/README.md) and [Cloudflare qualification sources](Development/CloudflareQualification/README.md). Retain recorded revisions, measurements, and exceptions. Never use archived run instructions as deployment guidance. See the [roadmap](ROADMAP.md) for completed development and qualification scope.

## Boundaries

- Treat WsprryPi and QRSSMac as read-only unless the owner separately authorizes changes in the specific repository. Preserve the [qualification evidence](docs/archive/qualification/qualification-inventory.md), including relevant untracked or ignored research if encountered. Never unlock, remove, or clean a worktree as part of ordinary development.
- Gate A covers repository documentation and setup. Gate B covers authorized local implementation and synthetic tests. Gates C through K are separate. Before any external request for approval, supply the purpose, accounts, necessary credentials, resources, traffic, maximum exposure, cost, accessibility, data sensitivity, stop conditions, cleanup, and verification. Use the complete gate table in Section 21.
- Never retrieve credentials without authorization. Keep private keys, tokens, capabilities, diagnostic submissions, plaintext, logs, and generated fixture collections outside Git. Never use production Dropbox storage for routine tests. Never automatically delete remote submissions during development. Preserve uncertain writes and evidence.
- No external benchmark, external account inspection, deployment, paid Cloudflare product, additional recurring expense, live cleanup test, or production activation without its specific authorization. Use deterministic local mocks that fail closed on unexpected network access. The [lab](Development/Qualification/README.md) is development-only and requires separate test scope.
- Preserve local exports, anonymous intake, project isolation, and existing contracts. Never weaken validation to satisfy a performance threshold. Always enforce local acceptance checks. Require pre-storage byte enforcement for unattended public uploads outside the following exception.
- **20 December 2026 · [ADR-027](docs/decisions/ADR-027.md).** The owner accepts residual Dropbox storage risk for both WsprryPi paths, one automatic grant per valid open issue and one grant per maintainer-issued PIN. Neither requires a pre-storage byte guarantee. Preserve single-use enforcement, reporting, interrupted-transfer recovery, emergency shutdown, and Free-plan qualification. The owner separately activated controlled intake under [Gate J](docs/archive/qualification/phase-8-1-10-gate-j.md#activation-result) on 21 December 2026. Preserve the spent ledger. No further deployment or change is authorized by that operation.

## Engineering and review

Use external build, DerivedData, and test output directories. Preserve required lockfiles. Use the Impeccable skill for UI implementation and review, including accessibility, display scaling, and light and dark appearances. Follow the [contribution guide](CONTRIBUTING.md). Keep prose paragraphs on one physical Markdown source line and use the Oxford comma.

Require project-specific compatibility checks for affected paths. Follow the [test strategy](docs/testing.md) and Section 20.5. Assess every phase adversarially, correct confirmed in-scope issues, rerun affected checks, and repeat full review until no actionable issues remain. Never count unavailable checks as passes. Report proposed, implemented, verified, and unresolved behavior separately. Include evidence, failed, skipped, and unperformed validation, remaining risk, documentation impact, and the stopping point.

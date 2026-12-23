# Support Inbox documentation

## Using Support Inbox

- [Evaluate offline](getting-started.md) with disposable reports before connecting an account.
- [Open and review submissions](development.md#use-the-wsprrypi-inbox), [manage invitations](invitations.md), and [recover archived cases](maintenance.md).

## Integrating an app

- [Receive your first encrypted report](integrate-your-app.md) walks through setup, automatic upload, and verification.
- [Review the code and locate the deployment target](../Services/Cloudflare/standard/README.md). Use the [Standard Report contract](../Contracts/Standard/README.md) for a new producer.
- [Build and run](development.md#build-and-run) and [test locally](testing.md).

## Maintaining the project

Start with the [repository instructions](../AGENTS.md) and [roadmap](../ROADMAP.md). Use the [implementation plan](implementation-plan.md), [execution guidance](development/implementation-prompt.md), and [decisions](decisions/README.md) for scope and authorization. The [evidence archive](archive/README.md) holds prior trials, handoffs, and completed assessments.

## Deployment status

[Phase 18 release qualification](release-qualification.md) records the supported test environment, local packaging procedure, recovery plan, and release blockers.

Use the [Gate J activation result](archive/qualification/phase-8-1-10-gate-j.md#activation-result) for the last recorded WsprryPi configuration, including the automatic issue allowance and five concurrent PINs. The [stop and rollback proposal](archive/qualification/phase-8-1-10-gate-j.md#stop-and-rollback) is historical. Its authority is spent. Earlier trial endpoints, transfer experiments, and cutover proposals are not installation instructions. A local project cannot authorize a deployment. Obtain fresh [Section 21 authorization](implementation-plan.md#21-external-execution-authorization-gates) before changing services or performing live checks. Release qualification and publication remain separate.

## Design and risk

- [Local macOS development](development.md) covers the build, manual imports, UI checks, and a worked example of adding a sample project.
- [Dropbox intake](dropbox-integration.md) explains the offline simulation, read-only client, and recovery limits.
- [Architecture](architecture.md) distinguishes the current and proposed data flows, trust checks, and operator decisions.
- [Local data model and recovery](data-model.md) covers the SQLite schema, job ownership, budgets, interruption decisions, and backup limits.
- [Submission lifecycle](submission-lifecycle.md) separates possession, verification, and maintainer decisions.
- [Cryptographic validation](cryptographic-validation.md) and [archive inspection](archive-inspection.md) define checks before review.
- [Offline contract checks](../Tests/Contracts/README.md) explain how to reproduce the synthetic comparisons.
- [Threat model](threat-model.md) maps each compromise to prevention and recovery.
- [Storage abuse prevention](storage-abuse-prevention.md) defines the admission and recovery requirements.
- [Cloudflare Free budget](cloudflare-free-budget.md) identifies the failed CPU gate and capacity assumptions.

## Working in this repository

Read the [repository instructions](../AGENTS.md), [contribution guide](../CONTRIBUTING.md), [testing strategy](testing.md), and [fixture policy](../Tests/Fixtures/README.md). Use the [security reporting guide](../SECURITY.md) for sensitive findings. The [changelog](../CHANGELOG.md) tracks unreleased work.

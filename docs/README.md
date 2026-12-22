# Support Inbox documentation

[Evaluate the app offline](getting-started.md) · [Build and test](development.md#build-and-run) · [Standard report contract](../Contracts/Standard/README.md) · [Walkthrough verification](development/phase-17-assessment.md)

Start with the [roadmap](../ROADMAP.md) for status, the [complete implementation plan](implementation-plan.md) for requirements, and the [implementation prompt](development/implementation-prompt.md) for execution boundaries. The [decision register](decisions/README.md) tracks unresolved questions.

- [WsprryPi APT handoff](development/wsprrypi-apt-handoff.md) covers Cloudflare ownership, GitHub distribution, and Dropbox boundaries.

- [WsprryPi controlled beta activation](phase-8-1.md) covers earlier rollback and historical verification. See [ADR-025](decisions/ADR-025.md) and the [WsprryPi implementation handoff](development/wsprrypi-pi-upload-handoff.md).

## Deployment status

[Phase 18 release qualification](release-qualification.md) records the supported test environment, local packaging procedure, recovery plan, and release blockers.

Use the [Gate J activation result](phase-8-1-10-gate-j.md#activation-result) for the last recorded WsprryPi configuration, including the automatic issue allowance and five concurrent PINs. The [stop and rollback proposal](phase-8-1-10-gate-j.md#stop-and-rollback) is historical. Its authority is spent. Earlier trial endpoints, transfer experiments, and cutover proposals are not installation instructions. A local project cannot authorize a deployment. Obtain fresh [Section 21 authorization](implementation-plan.md#21-external-execution-authorization-gates) before changing services or performing live checks. Release qualification and publication remain separate.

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
- [Phase 7 authorization plan](phase-7-authorization.md) lists the proposed execution limits, owner decisions, and stop conditions for each remaining gate.
- [WsprryPi Gate E preparation](phase-7-5-e2.md) records the E1 snapshot, temporary endpoint decision, and frozen offline controls.
- [WsprryPi Gate E execution ticket](phase-7-5-e3.md) records transient 1042 responses, bounded readiness, successful live controls, shutdown, and credential removal.
- [Option A offline results](option-a.md) cover separate project authorities, shared capacity, and qualification isolation.
- [Phase 7.6](phase-7-6.md) covers direct beta uploads and the stopped session pilot.
- [Phase 7.3 Worker](phase-7-worker.md) records the sanitized Gate C snapshot, offline test manifest, and remaining decisions.
- [Phase 7 evidence](upload-qualification.md) covers the bounded session model, local measurements, and unresolved gates.
- [Cloudflare service boundary](../Services/Cloudflare/README.md) describes the offline launcher and deployment prohibition.

## Compatibility and evidence

- [Existing project integration](existing-project-integration.md) identifies reviewed revisions and contract differences.
- [Contract ownership](../Contracts/README.md) separates existing formats from planned transport records.
- [Engineering handoff](wsprrypi-qualification.md) covers receipt compatibility and recovery scenarios.
- [Historical qualification evidence](qualification-evidence.md) explains the [sanitized measurements](local-qualification.csv).
- [Preservation inventory](qualification-inventory.md) maps the original research to the [offline qualification lab](../Development/Qualification/README.md).

## Working in this repository

Read the [repository instructions](../AGENTS.md), [contribution guide](../CONTRIBUTING.md), [testing strategy](testing.md), and [fixture policy](../Tests/Fixtures/README.md). Use the [security reporting guide](../SECURITY.md) for sensitive findings. The [changelog](../CHANGELOG.md) tracks unreleased work.

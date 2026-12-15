# Support Inbox implementation prompt

Use this prompt with the complete 27-section [Support Inbox implementation plan](../implementation-plan.md). The repository already contains the [research handoff](../wsprrypi-qualification.md) and the [offline lab](../../Development/Qualification/README.md). Their presence does not establish completion of Phase 0 or authorize any phase.

The following example applies only if the owner explicitly requests a Phase 0 review. Check the [roadmap](../../ROADMAP.md) before selecting work.

> Execute Phase 0 only under Gate A. Verify the existing checkout, reconcile the source references read-only, and complete and validate the documentation and repository configuration. Preserve the qualification lab and evidence. Stop after reporting. Do not stage, commit, push, or begin Phase 1.

## Establish the assignment

Read the owner's current instruction, the complete plan, and applicable repository instructions before acting. Use the repository plan and any explicit owner amendments. If the plan is missing, incomplete, or materially inconsistent with another supplied version, identify the missing authority before proceeding. Do not reconstruct it from this prompt. Treat Section 27 as a handoff template, never as a standing instruction to restart initialization.

Identify the one phase the owner has authorized and the applicable gates in Section 21. State the intended deliverables, permitted repositories, exclusions, and validation boundary. The sample instruction above becomes active only when issued by the owner. A request to draft or review a prompt, a roadmap entry, an open gate alone, or completion of an earlier phase does not select or authorize further work. Honor existing explicit authorization within its scope. Stop at the selected phase. In every phase, preserve existing work and do not stage, commit, push, publish, deploy, or open a pull request without explicit authorization for that action. Keep adjacent repositories read-only except for separately authorized producer changes. Use Impeccable whenever implementing or reviewing UI.

Use the plan's requirements, tasks, acceptance criteria, and evidence standards together. Keep proposed defaults provisional, preserve selected decisions, and leave owner decisions open. Resolve discrepancies using actual source for current behavior and the plan for intended behavior. Record material conflicts and block only dependent work. Never change a requirement to make a test pass.

## First assignment · Phase 0 and Gate A

Complete the documentation baseline in the existing independent repository. Follow Sections 3, 18, 19, 20.5, 21, 22, 23, and 27, using the rest of the plan to check the documentation. Keep the existing research assets intact. Do not implement an application, service, contract, generator, or test harness in this phase.

### 1. Verify the destination before writing

- Verify that the working directory belongs to the independent [lbussy/Support-Inbox](https://github.com/lbussy/Support-Inbox) checkout. Inspect applicable instructions, branch, working-tree status, worktrees, and sanitized remotes. Use **Support Inbox** as the product name.
- Check the default branch and upstream through authorized read-only access. Report unavailable facts and continue independent local checks. Never infer remote state from a failed request or retrieve credentials to resolve one.
- Preserve local changes. If the checkout or remote identity is unclear, stop affected writes and report the conflict. Do not initialize another repository, reset, clean, relocate work, or change remotes.
- Record starting state for comparison. Do not stage, commit, push, publish, open a pull request, or select a license.

### 2. Reconcile the source evidence without changing it

Review Section 3 against the [preservation inventory](../qualification-inventory.md). Start with applicable repository instructions. Use the recorded replacements for superseded experimental material. Inspect relevant producers, validators, documentation, and tests as source only. Capture actual branch, full HEAD, and relevant tracked modifications and untracked source identities. Use repository-relative paths and SHA-256 fingerprints for relevant nonprivate changed source and reports. Distinguish working copies from committed baselines. Do not enumerate private submissions, copy fixtures, expose account details, run adjacent projects, switch branches, or disturb experimental files.

- **WsprryPi** · Use the maintained repository at `69cc39dec7efee8e18c6ad6a4e6a35b23168ce43` for production references. Trace browser and standalone SSH receipt production, the production Dropbox issuer, and `scripts/maintainer/inspect_received_support_bundle.py`. Use the preserved lab, [qualification evidence](../qualification-evidence.md), and [sanitized measurements](../local-qualification.csv) for the uncommitted research. Check exact receipt bytes, serialization differences, schema, limits, naming, correlation, key binding, archive rules, and inspection outcomes. The original experimental worktree is unnecessary. Do not change or retire it.
- **QRSSMac** · Inspect the maintained QRSSMac repository, reviewed at `main` revision `4bc7945c639a60fa1594f12f703729173a7420d1`. Trace diagnostic collection, ZIP export, manifest and tests, tester instructions, menu bar, background lifecycle, and Keychain patterns. Check parent directory layout, required files, optional evidence, and collection modes. Separate observed ZIP behavior from proposed encrypted transport. Preserve manual transfers.
- Record each consequential finding with its source, compatibility impact, and unresolved questions. Identify missing or inaccessible references and drift. Mark source reconciliation incomplete wherever required evidence is unavailable. Do not claim a fresh measurement, live provider behavior, or source confirmation based solely on the plan.

### 3. Produce the complete Phase 0 baseline

Create or reconcile all 20 files in Section 18.3. Use the proposed README and ignore rules in Sections 18.4–18.5 as starting points. Write useful content for each file and create only directories needed by actual documents.

| Files | Required coverage |
|---|---|
| `README.md`, `ROADMAP.md`, `CHANGELOG.md` | Purpose, intended architecture, both projects, accurate status, all phases and acceptance status, and an Unreleased section without invented releases |
| `AGENTS.md`, `SECURITY.md`, `CONTRIBUTING.md` | Every instruction in Section 18.6, authorization boundaries, private disclosure guidance without invented contact details, development conventions, and validation expectations |
| `.gitignore`, `.gitattributes`, `.editorconfig` | Private material and build exclusions, reproducible lockfiles, text and binary treatment, UTF-8, indentation, and line endings |
| `docs/README.md`, `docs/implementation-plan.md` | Navigable index and complete supplied plan including evidence, tables, diagrams, gates, and handoff. Preserve status and meaning. Normalize only presentation escaping and Markdown formatting. |
| `docs/architecture.md`, `docs/threat-model.md`, `docs/existing-project-integration.md` | Component ownership, trust boundaries, threats, mitigations, recovery, reviewed revisions, source findings, differences, and open dependencies |
| `docs/cloudflare-free-budget.md`, `docs/storage-abuse-prevention.md` | Historical evidence, capacity arithmetic, thresholds, storage liabilities, transport candidates, unresolved provider behavior, and fail-closed fallback |
| `docs/testing.md`, `Contracts/README.md`, `Tests/Fixtures/README.md`, `Services/Cloudflare/README.md` | Test strategy and authorization, contract ownership and versioning, generated synthetic data rules, proposed coordinator responsibilities, and deployment prohibition |

Establish the Section 22 decision register under `docs/decisions/` with individual records ADR-001 through ADR-018, their specified statuses, rationale, consequences, and open questions. Cross-reference Section 23 owner decisions and their dependent phases. Do not invent identifiers, endpoints, licenses, key material, or signing details. Keep source references distinguishable from portable repository links. Use repository-relative paths and pinned revisions in place of machine-specific paths. Keep private material outside the repository. Use one physical Markdown source line per prose paragraph, retain structured blocks, and use the Oxford comma.

Review the proposed ignore rules against the intended tree. In particular, keep private diagnostic data excluded without hiding legitimate source directories or dependency lockfiles. Do not create empty application trees, Xcode projects, Swift packages, workflows, implementation stubs, or Phase 1 specifications. Do not access Dropbox or Cloudflare accounts, retrieve credentials, inspect real submissions, run benchmarks, deploy, or configure services.

## Requirements to preserve across assignments

Apply these checks to Phase 0 documentation and to later work only when its phase is authorized.

- **Architecture** · Maintain one native Apple silicon macOS menu bar application with shared infrastructure and reviewed project profiles. Producers retain consent, local export, and encryption responsibilities for new secure submissions. The Mac can be offline during intake. Use outbound discovery and durable recovery. Keep human acceptance explicit.
- **Integrity** · Separate transport state, verification results, and maintainer disposition. Bind exact receipt bytes and ciphertext to an authenticated declaration independent of the stored pair. Check provider identity and revision, actual sizes, ordinary SHA-256, Dropbox content hash, authenticated age decryption, original archive integrity, and archive safety in the applicable order. Never infer identity from hashes. Require explicit initial decryption approval, separate project keys, maintained cryptography, and private staging. Missing evidence blocks the associated verification claim.
- **Compatibility** · Preserve WsprryPi receipt v1 and strict Python inspector behavior for both producers without requiring canonical JSON. Preserve the QRSSMac internal v1 manifest, `full`, `app_only`, and `partial` outcomes, and optional evidence. Keep the future QRSSMac receipt separate. Ordinary ZIP files require explicit manual import and the persistent label “Legacy submission — sender integrity unverified.”
- **Containment** · Treat incoming bytes as hostile. Enforce actual processing limits, safe extraction, quarantine, and crash recovery. Never run uploaded content or automatically preview untrusted files. Protect credentials in Keychain, minimize logs and notifications, and preserve uncertain evidence. Keep downloads, cursor advancement, retries, promotion, and cleanup recoverable and idempotent. Retention intervals trigger review only.
- **Dropbox App Folders** · Follow [ADR-022](../decisions/ADR-022.md) and the [destination contract](../../Contracts/Common/declaration.md#dropbox-destination-binding). Require a distinct App Folder registration per project and independent writer and reader grants within each registration. Use only app-relative `/Incoming/` or synthetic `/_Qualification/Incoming/`. Never prefix API paths with `/Apps/` or trust a display name as identity. Preserve both old trees, grants, beta workflow, declarations, and liabilities. No Full Dropbox fallback.
- **Phase 7 transition** · Phase 7.4.4 passed metadata checks. Require separate approval for 7.4.5. Preserve [Gate B alignment](../option-a.md) across the Worker, Mac, stores, contract harness, and fixtures during authorized changes. Test equal paths in distinct namespaces, wrong registrations, stale cursors, credential separation, and rollback without rewriting prior destinations. Repeat offline qualification after relevant changes and record new evidence. Follow the [Gate D sequence](../phase-7-authorization.md#phase-744-app-folder-transition) only after fresh authorization. WsprryPi first. Defer QRSSMac provisioning.
- **Storage** · Local verification cannot enforce remote capacity. Require durable reservations, actual byte limits, exclusive operations, bounded lifetimes, replay protection, and reconciliation of uncertain appends, commits, and deletions. Account for all Section 6.6 liabilities and real available capacity. Local download alone releases no reservation. Keep provider credentials and session identifiers away from reporters.
- **Qualification** · Document all three Section 6.2 candidates and defer new transport experiments to authorized Phase 7 work. Bounded sessions and 256 KiB units remain candidates. Preserve the 25 MiB external upload result of 234 ms CPU and 658 ms wall time as reported evidence, with the separate 124 ms consumer measurement never subtracted. Distinguish loopback from Dropbox, local workerd results from deployed measurements, and illustrative budgets from verified entitlements. Require Section 7.2 thresholds separately by operation, including maximum CPU <10 ms, p95 ≤7 ms, and p99 ≤8 ms. Account for measurement precision. Keep unattended public uploads disabled until both storage and Free-plan gates pass. Preserve manual fallback and the $0 incremental recurring cost objective.

## Later assignments · select only the explicitly authorized row

Read the selected Section 19 phase in full. Verify its dependencies against actual evidence. Apply Sections 20–26 as relevant. The summaries below do not replace task lists, grant permissions, or extend the selected phase.

| Phase | Deliverable and stopping boundary |
|---|---|
| 1 | Specify contracts, lifecycle, trust, accounting, limits, and differential tests. Generate synthetic fixtures and isolated mocks with network access failing closed. Stop before application development. |
| 2 | Build the native shell, menu, window, settings, login option, and simulated workflows. Use Impeccable for UI implementation and review. Verify accessibility, appearance, scaling, and lifecycle without live services. |
| 3 | Implement SQLite ownership, migrations, jobs, resource accounting, and recovery. Test interruption, duplicate handling, and invalid transitions. |
| 4 | Implement bounded cryptographic verification, strict receipts, project key selection, and authorized decryption with test identities. Verify known answers and failure containment. |
| 5 | Implement bounded archive inspection, project profiles, quarantine, manual review, and legacy import. Demonstrate offline use without provider dependencies. |
| 6 | Implement read-only Dropbox discovery and download against mocks, including OAuth, cursors, revisions, and recovery. Separate live validation requires authorization. |
| 7 | Evaluate transport candidates, implement local coordinator simulations, and measure authorized qualification cases. Leave the gate open if provider evidence is missing or thresholds fail. |
| 8 | With Gate G, integrate qualified WsprryPi browser and SSH transport while preserving local export, anonymous reporting, issue restrictions, and signed configuration. |
| 9 | With Gate H, integrate qualified QRSSMac encrypted submission while preserving ZIP export, consent, partial evidence, cancellation, and fallback. |
| 10 | Implement retention review, cleanup preview, explicit approval, and reconciliation. Gate I controls remote deletion tests. Automatic deletion remains disabled. |
| 11 | Qualify installation, migration, recovery, security, dependencies, and distribution. Keep signing, notarization, publication, and production activation separately authorized. |

Gate B covers local implementation and synthetic tests within the selected scope. Gates C, D, E, and F separately govern external account inspection, Dropbox test configuration, isolated Cloudflare deployment, and controlled external benchmarks. Gate J governs production activation and Gate K governs signing, notarization, and publication. Approval for one action does not imply approval for others. Before seeking external authorization, provide all Section 21 details, including purpose, accounts, credentials required, resources, traffic, maximum exposure, cost, accessibility, sensitivity, stop conditions, cleanup, and verification. Never reuse earlier experiment permissions.

## Assess, correct, and reassess before reporting

1. Map every selected task and acceptance criterion to observed evidence. Include prohibitions and unchanged adjacent repositories. Distinguish passed, failed, skipped, blocked, and unperformed checks.
2. Perform a full adversarial assessment. For Phase 0, challenge wrong-directory and branch assumptions, overwritten work, missing untracked evidence, silent plan omissions, invented decisions, accidental secrets, misleading status, and permissions implied by future instructions. Check all 20 files, all 27 plan sections, all 18 decisions, links and anchors, whitespace, ignore behavior, cross-document consistency, and repository status including untracked files. Distinguish local links, machine-specific references, and external URLs. Check untracked documents directly because a clean Git diff can omit them. Verify references without contacting restricted services or disclosing local paths. Report any unreachable or untested targets.
3. For later phases, add relevant Section 20 cases, project compatibility, negative tests, interruption recovery, and resource limits. Use synthetic inputs, external build and DerivedData directories, and authorized environments only.
4. Treat any unmet required acceptance criterion as incomplete, even when the remaining work needs separate authorization. Record findings by severity, correct confirmed issues within scope, rerun affected checks, and conduct another full assessment from the original requirements. Always perform at least two full assessments. Repeat after every correction until a complete pass finds no further actionable in-scope issues. Preserve unresolved dependencies explicitly. Never turn a blocked check into a pass.
5. Report the selected phase and status, checkout path, branch, working-tree state, files changed, source revisions, evidence reconciled, decisions and remaining questions, security and privacy findings, corrections, validation results and limitations, documentation impact, incomplete work, and exact recommended next phase. For successful Phase 0, recommend Phase 1 — Contracts, threat model, and synthetic test infrastructure. Stop without starting it.

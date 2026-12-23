# Support Inbox roadmap

Initial development is complete. Phase 20 covers automated submissions for independent apps. The existing WsprryPi controlled beta remains separate. QRSSMac online integration and combined operation require a separate future decision. Keep existing offline compatibility and safety checks. See the [historical numbering key](#historical-numbering) for earlier records.

[ADR-028](docs/decisions/ADR-028.md) applies from Phase 14 and throughout retention. All diagnostic archives remain untrusted.

[Section 19 of the plan](docs/implementation-plan.md) defines acceptance for each phase. Work requires explicit selection and the relevant Section 21 gates. The [research lab](Development/Qualification/README.md) is independent historical evidence. Its presence does not count as product implementation.

| Phase | Scope | Status | Acceptance focus |
|---|---|---|---|
| 1 | Repository initialization and source reconciliation | Complete | Independent checkout, complete baseline, source reconciliation, reviewed links, and no production changes |
| 2 | Contracts, threat model, and synthetic test infrastructure | Complete | Both producer contracts, hostile cases, synthetic inputs, and fail-closed local mocks |
| 3 | Native macOS application foundation | Complete | Responsive native shell, menu bar lifecycle, accessibility, and Impeccable review |
| 4 | Local persistence and processing coordinator | Complete | Migrations, job recovery, idempotence, and bounded private storage |
| 5 | Cryptographic verification | Complete | Known answers, exact receipts, approved identities, and failure containment |
| 6 | Archive inspection and project profiles | Complete | Safe offline inspection, partial bundles, quarantine, and persistent legacy labels |
| 7 | Dropbox discovery and read-only intake | Complete | Read-only mocks, revision consistency, and cursor recovery. Separate approval for live tests |
| 8 | Cloudflare upload coordination and storage qualification | Complete | Follow-up moved to WsprryPi. [WsprryPi first](docs/decisions/ADR-020.md), then independent QRSSMac and combined evidence after release. [App Folder alignment](docs/decisions/ADR-022.md) passed locally. [Gate D isolation assessed](docs/archive/qualification/phase-7-authorization.md#phase-745-isolation-assessment). [WsprryPi adapter tested offline](docs/archive/qualification/option-a.md#phase-75-wsprrypi-only-rehearsal). [Gate E controls tested locally](docs/archive/qualification/phase-7-5-e2.md). [Temporary token-protected endpoint selected](docs/decisions/ADR-023.md). [Gate E live functional controls passed](docs/archive/qualification/phase-7-5-e3.md#revision-12-outcome). [historical milestone 7.6 direct transport passed](docs/archive/qualification/phase-7-6.md#live-execution). Intake was disabled at Phase 8 cleanup. [Gate I cleanup verified](docs/archive/qualification/phase-7-authorization.md#phase-78-cleanup). |
| 9 | WsprryPi producer integration | Complete | [Local integration](docs/archive/qualification/phase-8.md) preceded controlled activation. [WsprryPi 7.9 controlled beta exception](docs/decisions/ADR-020.md#phase-79-wsprrypi-decision), Gate G, both WsprryPi paths, v1 compatibility, and local export |
| 10 | WsprryPi controlled beta with issue and PIN submissions | Complete | No tester access at initial cutover. [Activation](docs/archive/qualification/phase-8-1.md#activation-result) and [legacy shutdown](docs/archive/qualification/phase-8-1.md#legacy-issuer-retirement). |
| 11 | [Issue and PIN intake](docs/decisions/ADR-027.md) | Complete | [R19 C/E/F closed](docs/archive/qualification/phase-8-1-10-qualification-r19.md#accepted-closeout) · [Synthetic delivery passed](docs/archive/qualification/phase-8-1-10-delivery.md) · [Readiness assessed](docs/archive/qualification/phase-8-1-10-readiness.md#result) · [Exceptions accepted](docs/decisions/ADR-027.md#controlled-activation-exceptions) · [Gate J active](docs/archive/qualification/phase-8-1-10-gate-j.md#activation-result) · Both production paths verified. One automatic grant per open issue, maintainer PINs for private contacts and follow-ups, optional local records, later issue linking, and storage reporting. |
| 12 | [Live Mac inbox](docs/development.md#use-the-wsprrypi-inbox) | Complete | Private installation verified live issue and PIN rows, unattended reader access, and five-minute monitoring. |
| 13 | [New packet alerts](docs/development.md#new-packet-alerts) | Complete | Show one macOS alert per check that finds new WsprryPi packets ready for inspection. |
| 14 | [Permanent archive containment](docs/decisions/ADR-028.md) | Complete | Treat all archives as untrusted throughout retention. |
| 15 | [Retention, cleanup, and maintenance](docs/maintenance.md) | Complete | [Inbox, Archived, file links, and recovery](docs/maintenance.md). Gate I remains separate |
| 16 | [External application definitions](docs/implementation-plan.md#phase-16--external-application-definitions) | Complete | [Acceptance evidence](docs/archive/development/phase-16-assessment.md). Discover one folder per application under Dropbox Support Inbox. Monitor encrypted pairs and support manual imports without rebuilding. Review optional Branding assets and Configuration JSON. Verify isolation and recovery. |
| 17 | [Documentation](docs/implementation-plan.md#phase-17--documentation) | Complete | [Offline evaluation](docs/getting-started.md) and [clean-checkout evidence](docs/archive/development/phase-17-assessment.md). |
| 18 | [Release qualification](docs/release-qualification.md) | Complete | Personal installation, local rebuilds, Keychain continuity, recovery, and sleep/wake. No binary distribution. |
| 19 (post-release) | QRSSMac producer integration | Deferred | QRSSMac and combined qualification, Gate H, ordinary ZIP fallback, encrypted submission, consent, and partial evidence |
| 20 (post-release) | [Automated Standard Report submissions](docs/integrate-your-app.md) | Development complete | [Client and Worker](Services/Cloudflare/standard/README.md) verified offline. See the [original plan](docs/development/phase-20-plan.md) for qualification criteria. Independent live setup and Free-plan performance remain unverified. |

The [Phase 2 contracts](Contracts/README.md) and [offline checks](Tests/Contracts/README.md) establish a baseline for future implementation. The [Phase 3 app](docs/development.md) initially used synthetic data only. The [Phase 4 ledger](docs/data-model.md) keeps synthetic jobs and downloaded files. [Phase 5](docs/cryptographic-validation.md) verifies synthetic encrypted pairs with disposable identities through archive hashing. [Phase 6](docs/archive-inspection.md) adds manual local inspection, bounded in-memory extraction, and quarantine. [Phase 7](docs/dropbox-integration.md) adds read-only discovery, downloads, and recovery validated against local mocks. Live Dropbox qualification remains separate. [Phase 8](docs/archive/qualification/upload-qualification.md) completed the local simulation and [offline Worker rehearsal](docs/archive/qualification/phase-7-worker.md). The [Option A rehearsal](docs/archive/qualification/option-a.md) separates project ledgers. Unrestricted public intake remains deferred pending [provider and Free-plan qualification](docs/archive/qualification/upload-qualification.md). No subsequent work is authorized by this roadmap.

Review [open decisions](docs/decisions/README.md) before dependent work. A failed public transport gate leaves manual intake available. Describe any limited offline release accurately and obtain separate release authorization.

## Historical numbering

Use the current numbers for new work. Historical evidence, decision records, filenames, and substeps retain their original identifiers. QRSSMac integration also appeared as Phase 9 before it moved to the end of the schedule.

| Current | Former |
|---:|---:|
| 1 | 0 |
| 2 | 1 |
| 3 | 2 |
| 4 | 3 |
| 5 | 4 |
| 6 | 5 |
| 7 | 6 |
| 8 | 7 |
| 9 | 8 |
| 10 | 8.1 |
| 11 | 8.1.10 |
| 12 | 8.2 |
| 13 | 8.3 |
| 14 | Before 10 |
| 15 | 10 |
| 16 | 10.1 |
| 17 | 10.2 |
| 18 | 11 |
| 19 | 12 |

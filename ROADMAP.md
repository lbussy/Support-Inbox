# Support Inbox roadmap

The first release covers WsprryPi. Schedule all remaining QRSSMac work, including provisioning, producer changes, and independent and combined qualification, after publication. Keep existing offline compatibility and safety checks for shipped code. Phase 9 retains its original number for traceability.

[ADR-028](docs/decisions/ADR-028.md) applies before Phase 10 and throughout retention. All diagnostic archives remain untrusted.

[Section 19 of the plan](docs/implementation-plan.md) defines acceptance for each phase. Work requires explicit selection and the relevant Section 21 gates. The [research lab](Development/Qualification/README.md) is independent historical evidence. Its presence does not count as product implementation.

| Phase | Scope | Status | Acceptance focus |
|---|---|---|---|
| 0 | Repository initialization and source reconciliation | Complete | Independent checkout, complete baseline, source reconciliation, reviewed links, and no production changes |
| 1 | Contracts, threat model, and synthetic test infrastructure | Complete | Both producer contracts, hostile cases, synthetic inputs, and fail-closed local mocks |
| 2 | Native macOS application foundation | Complete | Responsive native shell, menu bar lifecycle, accessibility, and Impeccable review |
| 3 | Local persistence and processing coordinator | Complete | Migrations, job recovery, idempotence, and bounded private storage |
| 4 | Cryptographic verification | Complete | Known answers, exact receipts, approved identities, and failure containment |
| 5 | Archive inspection and project profiles | Complete | Safe offline inspection, partial bundles, quarantine, and persistent legacy labels |
| 6 | Dropbox discovery and read-only intake | Complete | Read-only mocks, revision consistency, and cursor recovery. Separate approval for live tests |
| 7 | Cloudflare upload coordination and storage qualification | Complete | Follow-up moved to WsprryPi. [WsprryPi first](docs/decisions/ADR-020.md), then independent QRSSMac and combined evidence after release. [App Folder alignment](docs/decisions/ADR-022.md) passed locally. [Gate D isolation assessed](docs/phase-7-authorization.md#phase-745-isolation-assessment). [WsprryPi adapter tested offline](docs/option-a.md#phase-75-wsprrypi-only-rehearsal). [Gate E controls tested locally](docs/phase-7-5-e2.md). [Temporary token-protected endpoint selected](docs/decisions/ADR-023.md). [Gate E live functional controls passed](docs/phase-7-5-e3.md#revision-12-outcome). [Phase 7.6 direct transport passed](docs/phase-7-6.md#live-execution). Intake was disabled at Phase 7 cleanup. [Gate I cleanup verified](docs/phase-7-authorization.md#phase-78-cleanup). |
| 8 | WsprryPi producer integration | Complete | [Local integration](docs/phase-8.md) preceded controlled activation. [WsprryPi 7.9 controlled beta exception](docs/decisions/ADR-020.md#phase-79-wsprrypi-decision), Gate G, both WsprryPi paths, v1 compatibility, and local export |
| 8.1 | WsprryPi controlled beta with issue and PIN submissions | Complete | No tester access at initial cutover. [Activation](docs/phase-8-1.md#activation-result) and [legacy shutdown](docs/phase-8-1.md#legacy-issuer-retirement). |
| 8.1.10 | [Issue and PIN intake](docs/decisions/ADR-027.md) | Complete | [R19 C/E/F closed](docs/phase-8-1-10-qualification-r19.md#accepted-closeout) · [Synthetic delivery passed](docs/phase-8-1-10-delivery.md) · [Readiness assessed](docs/phase-8-1-10-readiness.md#result) · [Exceptions accepted](docs/decisions/ADR-027.md#controlled-activation-exceptions) · [Gate J active](docs/phase-8-1-10-gate-j.md#activation-result) · Both production paths verified. One automatic grant per open issue, maintainer PINs for private contacts and follow-ups, optional local records, later issue linking, and storage reporting. |
| 8.2 | [Live Mac inbox](docs/development.md#use-the-wsprrypi-inbox) | Complete | Private installation verified live issue and PIN rows, unattended reader access, and five-minute monitoring. |
| 8.3 | [New packet alerts](docs/development.md#new-packet-alerts) | Complete | Show one macOS alert per check that finds new WsprryPi packets ready for inspection. |
| Before 10 | [Permanent archive containment](docs/decisions/ADR-028.md) | Complete | Treat all archives as untrusted throughout retention. |
| 10 | [Retention, cleanup, and maintenance](docs/development/phase-10-prompt.md) | Complete | [Local review, archive, and offline recovery](docs/maintenance.md). Reader stays read-only. Gate I remains separate |
| 10.1 | [Documentation](docs/implementation-plan.md#phase-101--documentation) | Not started | Reconcile engineering references and verify the adoption guide from a clean checkout. |
| 11 | Release qualification | Not started | Security, installation, migration, recovery, and reproducibility. Gates J and K remain separate |
| 9 (post-release) | QRSSMac producer integration | Not started | QRSSMac and combined qualification, Gate H, ordinary ZIP fallback, encrypted submission, consent, and partial evidence |

The [Phase 1 contracts](Contracts/README.md) and [offline checks](Tests/Contracts/README.md) establish a baseline for future implementation. The [Phase 2 app](docs/development.md) initially used synthetic data only. The [Phase 3 ledger](docs/data-model.md) keeps synthetic jobs and downloaded files. [Phase 4](docs/cryptographic-validation.md) verifies synthetic encrypted pairs with disposable identities through archive hashing. [Phase 5](docs/archive-inspection.md) adds manual local inspection, bounded in-memory extraction, and quarantine. [Phase 6](docs/dropbox-integration.md) adds read-only discovery, downloads, and recovery validated against local mocks. Live Dropbox qualification remains separate. [Phase 7](docs/upload-qualification.md) completed the local simulation and [offline Worker rehearsal](docs/phase-7-worker.md). The [Option A rehearsal](docs/option-a.md) separates project ledgers. Unrestricted public intake remains deferred pending [provider and Free-plan qualification](docs/upload-qualification.md). No subsequent work is authorized by this roadmap.

Review [open decisions](docs/decisions/README.md) before dependent work. A failed public transport gate leaves manual intake available. Describe any limited offline release accurately and obtain separate release authorization.

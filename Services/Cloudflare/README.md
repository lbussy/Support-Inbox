# Cloudflare coordinator and offline Worker

**Offline only.** The Node model and the [experimental Worker](src/worker.mjs) share coordinator code. Each project has a separate SQLite ledger, credentials, and [bounded allocation](src/partition.mjs). The Worker runs under local workerd with private service bindings and a synthetic provider. There is no network listener, public route, live provider connection, or active deployment configuration. It cannot issue a Dropbox link. Public submission stays disabled. The [Phase 7 report](../../docs/upload-qualification.md) records the evidence and remaining gates.

## Run from the repository root

Use macOS with Bash, sandbox-exec, Python 3, and Node 26.15.0 with built-in SQLite. No npm installation is needed. For cross-project checks, also meet the [contract launcher prerequisites](../../Tests/Contracts/README.md).

```bash
bash Services/Cloudflare/run.sh
bash Services/Cloudflare/test-worker.sh "$WORKERD" wsprrypi
bash Services/Cloudflare/test-worker.sh "$WORKERD"
SUPPORT_TEST_COORDINATOR=1 bash Tests/Contracts/run.sh ../WsprryPi ../QRSSMac
```

The [local launcher](run.sh) copies only the model and synthetic tests into a new mode-restricted directory under /private/tmp. It clears the inherited application environment, denies network access including loopback, probes the denial, and removes its own temporary tree on exit. A failed probe or missing tool stops the run. Keep any retained output private and outside synchronized folders. The [Worker launcher](test-worker.sh) requires WORKERD to point to the already installed workerd-darwin-arm64 1.20261203.1 executable. It checks the pinned SHA-256, tests network denial, generates disposable bindings, runs independent SQLite-backed trials, and removes the temporary tree. Do not run the generator directly. The [Option A report](../../docs/option-a.md) describes the manifest, build digest, and limitations. The `wsprrypi` selector builds only the WsprryPi controls and pilot. Omitting it runs both again plus the two-project controls and pilot. The fourth command uses pinned producer references without modifying their checkouts. None of these commands runs the historical benchmark.

See the [Phase 7.5 manifest](../../docs/option-a.md#phase-75-wsprrypi-only-rehearsal) for source identities, local counts, and the live write hold. The [adapter tests](tests/adapter.test.mjs) exercise the synthetic capacity, route, and metadata checks.

## Gate E local validation

Use the same macOS prerequisites and a preinstalled local toolchain containing Wrangler 4.171.1 and the pinned workerd binary. From the repository root run `bash Services/Cloudflare/test-gate-e.sh "$MODULES"` where MODULES points to that toolchain’s node_modules directory. No dependency installation is required. The [launcher](test-gate-e.sh) clears inherited credentials, denies networking, checks the frozen manifest, runs [Node tests](tests/gate-e.test.mjs) and a [workerd driver](tests/gate-e-driver.mjs), and compares Wrangler dry-run output with the source. Temporary settings and keys stay in private scratch. The [control candidate](../../docs/phase-7-5-e2.md) is separate from the synthetic intake Worker. The template requests a temporary public `workers.dev` URL with previews disabled. The [authorization boundary](../../docs/decisions/ADR-023.md) requires a fresh 256-bit bearer token, a separate stop token, and an approved account label and window. No live deployment is authorized.

## Test boundaries

- [Contract](src/contract.mjs) validates a closed flat receipt, preserves original-byte hashes, and signs or verifies a test-only Ed25519 completion envelope. This local serialization grants no production trust.
- [Ledger](src/ledger.mjs) owns a private SQLite database for each project. Only the trusted harness supplies the policy, edge pseudonym input, clock, proof key, capacity snapshot, and audit. Treat the database as sensitive. It holds provider session references and metadata. Reporter capabilities are stored only as digests.
- [Coordinator](src/coordinator.mjs) models one bounded request per unit, a separate completion operation, and maintainer-only recovery and record lookup. Its internal methods are not an HTTP interface. Only the grant response, confirmed offset, and storage status belong on the reporter side.
- [Doubles](tests/model.mjs) use disposable keys, a synthetic issue rule, a private eligibility assertion, and an in-memory provider. The provider deliberately accepts arbitrary total session sizes to exercise coordinator enforcement. Its operation journal supplies stronger recovery evidence than a normal provider offset hint.
- [Intake tests](tests/intake.test.mjs), [adversarial tests](tests/adversarial.test.mjs), and a [crash child](tests/interruption.mjs) cover admission, concurrency, recovery, settlement, and spoofed evidence. [Size trials](tests/screen.mjs) report local process CPU. The [compatibility probe](tests/compatibility.mjs) checks encrypted synthetic pairs inside the independent contract harness.

## Gate E3 operator

[Gate E3](../../docs/phase-7-5-e3.md) uses a separate Python 3 operator. From the repository root on the reviewed Mac, run the synthetic suite with networking denied.

```sh
env -i PATH="$PATH" /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' python3 -I -B Services/Cloudflare/tests/gate_e_operator_test.py
```

The module has no command-line deployment entry point. A private supervisor calls `execute` with a single-use `DashboardRun`, the exact account ID, label, origin, and first campaign and start times in whole UTC epoch seconds. Use a dedicated main thread without debugging, secret-bearing tracing, or inherited alarm timers. Python’s standard HTTPSConnection handles HTTP/1.1, TLS, and request framing. The operator meters bytes, keeps a 12-second alarm per request, and isolates management credentials from the reusable Worker client. No automatic HTTP retries, redirects, or Wrangler authentication. The [execution ticket](../../docs/phase-7-5-e3.md) limits explicit retries. HTTP byte counts exclude TLS framing and separate console activity. An interrupted transfer can leave incomplete counts. Reserve full bounds on failures.

The dashboard implementation must return lazy sequences of single-action callables for `baseline`, `token`, `usage`, `contain`, and `revoke_current`. Charge each action before dispatch, including focus and confirmations. Sequence construction and iteration must be free of side effects. Bound each callback to 12 seconds or less and provide independent owner recovery if the process dies. The final action returns the required baseline evidence map, the fresh management token in memory, or an explicit Boolean for the other operations. Verify the exact one-time token identity, permission, and lifetime before confirmation. On uncertain issuance reconcile only that run’s credential. If absent, confirm absence. Never select a token by position. A dashboard recovery action must verify ownership before disabling any URL. Do not reuse test doubles, synthetic assertions, or guessed byte ceilings for live approval.

[Metadata review](../../docs/phase-7-5-e3.md#read-only-review-and-verifier-correction--16-december-2026-utc) distinguishes disabled ingress from deployment readiness. The private report uses separate check codes for staging and closure. A disabled route alone cannot qualify the deployment. The first-run path refuses nonempty inventory. [Existing-resource recovery](../../docs/phase-7-5-e3.md#e3-revision-2--proposed-recovery-ticket) requires a private Recovery object and a distinct dashboard approval callback. Cross-check the private namespace and reference IDs and the recorded version before constructing the pins. A nonempty account never selects this path automatically.

No live dashboard driver is bundled. The supervisor counts each dashboard interaction against the action limit only. It must account for programmatic API and probe bytes, validate the private ticket and dashboard observations, monitor for unexpected traffic, and keep secret values out of artifacts. Use the dashboard fallback if route verification is inconclusive. An uncertain mutation, missing evidence, or failed containment requires owner review.

See [storage accounting](../../docs/storage-abuse-prevention.md), [cost limits](../../docs/cloudflare-free-budget.md), and [the preserved research](../../Development/Qualification/README.md). Section 21 of the [plan](../../docs/implementation-plan.md) requires distinct approvals for account access, configuration, deployment, benchmarking, cleanup, and activation.

## Phase 7.6 upload pilot

The [pilot](../../docs/phase-7-6.md) is a separate outbound-capable candidate. Its checked-in template disables ingress and writes. Run only the isolated harness with the same local node_modules used for Gate E, Node 26, age, and age-keygen on PATH.

```bash
bash Services/Cloudflare/test-pilot.sh "$MODULES"
```

For a supervised run, [generate](pilot/fixtures.mjs) both fixtures in memory. Bind the two describe results by binding digest to CANARY and LARGE. Supply the verified account and registration digest ACCOUNT_APP, exact FOLDER ID, hostname LABEL, and UTC epoch milliseconds as strings FIRST (campaign start), START, and END. Use separate random hex ACCESS, OPERATOR, DRIVER, PROOF, SOURCE, and CAPACITY values. Provide only WRITER and base64 PKCS8 SIGNING on the Worker side and only READER and base64 SPKI PUBLIC on the driver side for those roles. Never save a populated configuration in Git.

Call runPilot(config, fixtures, hooks) from the supervising process. The capacity hook takes the namespace and returns namespace, measured (epoch milliseconds), and available (net free bytes). The checkpoint hook must return true only after evaluating each verified batch against live telemetry. The optional send hook wraps fetch for accounting. The local doubles cannot supply live observations. Management-plane provisioning, scope verification, telemetry collection, and independent shutdown remain operator responsibilities. Do not reuse the control-only Gate E launcher for uploads.

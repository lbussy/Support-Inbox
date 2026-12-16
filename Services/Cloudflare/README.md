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

Use the same macOS prerequisites and a preinstalled local toolchain containing Wrangler 4.171.1 and the pinned workerd binary. From the repository root run `bash Services/Cloudflare/test-gate-e.sh "$MODULES"` where MODULES points to that toolchain’s node_modules directory. No dependency installation is required. The [launcher](test-gate-e.sh) clears inherited credentials, denies networking, checks the frozen manifest, runs [Node tests](tests/gate-e.test.mjs) and a [workerd driver](tests/gate-e-driver.mjs), and compares Wrangler dry-run output with the source. Temporary settings and keys stay in private scratch. The [control candidate](../../docs/phase-7-5-e2.md) is separate from the synthetic intake Worker. No live deployment is authorized.

## Test boundaries

- [Contract](src/contract.mjs) validates a closed flat receipt, preserves original-byte hashes, and signs or verifies a test-only Ed25519 completion envelope. This local serialization grants no production trust.
- [Ledger](src/ledger.mjs) owns a private SQLite database for each project. Only the trusted harness supplies the policy, edge pseudonym input, clock, proof key, capacity snapshot, and audit. Treat the database as sensitive. It holds provider session references and metadata. Reporter capabilities are stored only as digests.
- [Coordinator](src/coordinator.mjs) models one bounded request per unit, a separate completion operation, and maintainer-only recovery and record lookup. Its internal methods are not an HTTP interface. Only the grant response, confirmed offset, and storage status belong on the reporter side.
- [Doubles](tests/model.mjs) use disposable keys, a synthetic issue rule, a private eligibility assertion, and an in-memory provider. The provider deliberately accepts arbitrary total session sizes to exercise coordinator enforcement. Its operation journal supplies stronger recovery evidence than a normal provider offset hint.
- [Intake tests](tests/intake.test.mjs), [adversarial tests](tests/adversarial.test.mjs), and a [crash child](tests/interruption.mjs) cover admission, concurrency, recovery, settlement, and spoofed evidence. [Size trials](tests/screen.mjs) report local process CPU. The [compatibility probe](tests/compatibility.mjs) checks encrypted synthetic pairs inside the independent contract harness.

See [storage accounting](../../docs/storage-abuse-prevention.md), [cost limits](../../docs/cloudflare-free-budget.md), and [the preserved research](../../Development/Qualification/README.md). Section 21 of the [plan](../../docs/implementation-plan.md) requires distinct approvals for account access, configuration, deployment, benchmarking, cleanup, and activation.

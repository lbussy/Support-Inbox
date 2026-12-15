# Cloudflare coordinator simulation

**Offline only.** This is an independent Node and SQLite model of the proposed upload protocol. It has no Worker entry point, routing, service bindings, outbound client, deploy configuration, or production credentials. It cannot issue a Dropbox link. Public submission stays disabled. The [Phase 7 report](../../docs/upload-qualification.md) records the evidence and remaining gates.

## Run from the repository root

Use macOS with Bash, sandbox-exec, Python 3, and Node 26.15.0 with built-in SQLite. No npm installation is needed. For cross-project checks, also meet the [contract launcher prerequisites](../../Tests/Contracts/README.md).

```bash
bash Services/Cloudflare/run.sh
SUPPORT_TEST_COORDINATOR=1 bash Tests/Contracts/run.sh ../WsprryPi ../QRSSMac
```

The [local launcher](run.sh) copies only the model and synthetic tests into a new mode-restricted directory under /private/tmp. It clears the inherited application environment, denies network access including loopback, probes the denial, and removes its own temporary tree on exit. A failed probe or missing tool stops the run. Keep any retained output private and outside synchronized folders. The second command uses pinned producer references without modifying their checkouts. Neither command runs the historical benchmark.

## Test boundaries

- [Contract](src/contract.mjs) validates a closed flat receipt, preserves original-byte hashes, and signs or verifies a test-only Ed25519 completion envelope. This local serialization grants no production trust.
- [Ledger](src/ledger.mjs) owns a private SQLite database shared across both projects. Only the trusted harness supplies the policy, edge pseudonym input, clock, proof key, capacity snapshot, and audit. Treat the database as sensitive. It holds provider session references and metadata. Reporter capabilities are stored only as digests.
- [Coordinator](src/coordinator.mjs) models one bounded request per unit, a separate completion operation, and maintainer-only recovery and record lookup. Its internal methods are not an HTTP interface. Only the grant response, confirmed offset, and storage status belong on the reporter side.
- [Doubles](tests/model.mjs) use disposable keys, a synthetic issue rule, a private eligibility assertion, and an in-memory provider. The provider deliberately accepts arbitrary total session sizes to exercise coordinator enforcement. Its operation journal supplies stronger recovery evidence than a normal provider offset hint.
- [Intake tests](tests/intake.test.mjs), [adversarial tests](tests/adversarial.test.mjs), and a [crash child](tests/interruption.mjs) cover admission, concurrency, recovery, settlement, and spoofed evidence. [Size trials](tests/screen.mjs) report local process CPU. The [compatibility probe](tests/compatibility.mjs) checks encrypted synthetic pairs inside the independent contract harness.

See [storage accounting](../../docs/storage-abuse-prevention.md), [cost limits](../../docs/cloudflare-free-budget.md), and [the preserved research](../../Development/Qualification/README.md). Section 21 of the [plan](../../docs/implementation-plan.md) requires distinct approvals for account access, configuration, deployment, benchmarking, cleanup, and activation.

# WsprryPi intake qualification · Q810 revision 1

**Historical. Started 20 December 2026 at 15:21:30 UTC and stopped at 15:22:36 UTC at Gate C for insufficient CPU telemetry evidence. E and F did not start. No deployment. See [revision 2](phase-8-1-10-qualification-r2.md) for the proposed restart.** [Section 21](../../implementation-plan.md#21-external-execution-authorization-gates) and [ADR-027](../../decisions/ADR-027.md) apply. This ticket covers one controlled screening run. It cannot activate automatic intake or qualify actual Dropbox writes.

## Approved scope

> Approve Q810 revision 1 for Gates C, E, and F in sequence, including offline fixture preparation, temporary isolated access and shutdown within the stated limits. Start the clock on my explicit start instruction. Stop on any failed prerequisite. No production changes, Dropbox operations, or Gate J.

Record the dated decision and exact UTC start privately. Authorization expires unused after seven days from approval. One continuous window, maximum four hours from start. C ends by T+60 minutes, E by T+120, F by T+210, closure by T+240. Finish offline preparation before starting. No automatic extension, retry campaign, or carryover of previous authority. A single decision covers all three gates within this envelope. Material changes require a revised ticket.

The maintainer owns the Cloudflare session and independent emergency stop. Codex operates the local driver and approved temporary resources. Use the WsprryPi Cloudflare account only. Exclude the personal account, production support Worker and namespace, signed policy, hosted packages, DNS, custom domains, real submissions, existing invitations, and all Dropbox credentials, files, quota and account-space queries. No real reporter identities, email, GitHub writes, paid tools, upgrades or billable overage. Expected and maximum incremental spend **$0**.

## Offline prerequisite and isolation

Pin Support Inbox 83af7ca4069f7bbf27d4b7134fc9f1803e9a7539f2ed6534dbd4e7683a0f57dd, Cloudflare source tree af0ed6dfa3045ed9d63c99516c1e2d83851112993862bd0b822fef18b9eb28a7. See [Gate B evidence](phase-8-1-10.md). The existing qualification mode bypasses automatic admission and refuses invitations. Beta mode targets production paths. Neither is safe to deploy directly for this exercise.

Prepare a test-only entry point and driver outside production routing. Invoke the pinned handler internally with the canonical request origin, a fresh dedicated SQLite namespace, synthetic credentials and a local Dropbox double. Intercept all provider calls before network dispatch. Only permit HTTPS GET to the exact fixed GitHub repository issue API for approved numbers during F. Reject redirects, arbitrary URLs, all Dropbox egress and every unlisted request. Use dummy upload responses and no usable capabilities. Fail closed on unknown configuration. Run the network-denied harness, including an egress trap, unauthorized probes, request ceilings, concurrent stop, expiry and driver failure. Verify no real provider credentials or production resource bindings can be used.

Record the exact source, wrapper, driver, bundled artifact and configuration SHA-256 digests in a private manifest. Require independent comparison of reviewed and deployed bytes or equivalent immutable version evidence. Neither the Git tree ID nor a successful build substitutes for a reviewed deployment digest. Missing evidence blocks E.

## C · Read-only discovery

Use the existing owner-managed dashboard session. Verify the account alias, Free entitlement, usage, reset times, remaining Worker and SQLite headroom, CPU measurement precision, redaction controls, existing account subdomain, namespace isolation and independent route-disable rights. Review only production deployment metadata needed to exclude it. No access to production bindings' values, ledger rows, logs, content, or issue allowances. Record production version and route identifiers privately for comparison after shutdown.

Select existing public WsprryPi/WsprryPi examples via read-only inspection, one open issue, one closed issue and one PR. Record only the numbers and expected states. No manufactured issues or state changes. Freeze the exact temporary hostname, window, build digest, operator, traffic manifest, quotas and stop procedure before E. Stop if any cannot be resolved within scope. Budget at least twice the planned remaining request, storage and duration consumption after existing use and production reserve. If available telemetry cannot establish safe headroom or measure the required CPU classes, stop with the missing evidence.

## E · Isolated deployment and stop rehearsal

Request a new temporary Worker named si-q810-r1, one new SQLite namespace and one instance in the WsprryPi account. Abort on any resource collision. Bind only si-q810-r1.<existing-account-subdomain>.workers.dev. No registration, previews, production routes, schedules or queues. This requests temporary use of the [ADR-023](../../decisions/ADR-023.md) protection pattern for this ticket only. Previous approvals have expired.

Use owner-managed dashboard access or a dedicated expiring WsprryPi account Workers Scripts Write credential only if needed. Never export production secrets. Management rights may extend beyond the candidate. Require target checks before each mutation. Generate independent 256-bit driver and stop secrets and distinct ephemeral test-only PIN roles. Keep secrets in private process input or secret bindings. Never log bodies, headers, PINs, URLs containing capabilities or account identifiers.

Stage disabled. Verify deny-by-default before body handling, exact host, no redirects, fresh outer authorization independent of inner role checks, hard UTC expiry and durable one-run counters. Prove missing and wrong credentials cannot reach the object or providers. Rehearse authenticated stop and independent management-plane URL disablement, confirm denial, then keep the URL off until F. E permits control probes only. No external provider requests. Re-enable only the same verified build for F with a fresh window credential and no reset of campaign budgets.

## F · Controlled screening

Use only the local driver. Verify the active version, isolated binding, expiry, operator stop, telemetry and remaining budget before enabling the test URL. Begin with one protected denial and check CPU evidence before proceeding.

1. Exercise the exact Option B declaration and malformed variant. The malformed body must make zero upstream calls. Check closed issue and pull request denial, then race two requests for the same open issue. Require one grant, one exhausted response and no second grant on replay. Confirm the charged stem matches both simulated destinations.
2. Exercise up to five simultaneous private invitations, deny the sixth, revoke one and check another independently. Redeem one as a follow-up, another as a private submission. Verify null issue URL, exact stem, case and artifact binding, replay denial, reader-only grant pagination and no secret disclosures.
3. Inject outage, stale lookup, partial link creation and shutdown in the double. Confirm no charge before admission, retained charge after authorization, and no returned links after stop. Verify PIN-only recovery without resetting prior counts. Do not create synthetic failures against GitHub.
4. Report per-operation Worker and object CPU separately for lookup, denial, charge, PIN management, redemption, history and stop. Record sample count, maximum, p95, p99, precision, errors, elapsed time, SQLite usage and budget consumption. Apply [Section 7.2](../../implementation-plan.md#72-engineering-acceptance-thresholds) conservatively, maximum below 10 ms, p95 at most 7 ms and p99 at most 8 ms. No averages as substitutes. Small samples are screening evidence only. Sparse, rounded or missing measurements cannot establish percentile qualification.

## Hard ceilings and stop conditions

| Scope | Expected | Maximum including retries and checks |
|---|---|---|
| C | 10–15 actions | 30 actions, 4 MiB control payloads |
| E | 15–20 actions | 30 actions including 10 probes, 4 MiB control payloads |
| F | 40–60 driver requests, 5 GitHub calls | 100 driver requests, 10 GitHub calls, 12 MiB total controlled payloads |
| F test state | 1 issue and 2 PIN grants | 1 issue grant, 5 PIN grants, 12 simulated links, 5 active PINs, 1 MiB new logical test records |
| Closure | 10 actions | 20 actions, 4 MiB control payloads reserved for shutdown |

Cap each driver control body at 32 KiB, the existing invitation body at 512 bytes and each GitHub response consumed at 512 KiB. Abort before the next operation would exceed a budget. Zero diagnostic uploads, zero Dropbox requests and zero stored Dropbox bytes. These ceilings bound controlled traffic only. The temporary URL is internet reachable and unsolicited denials can consume Free quota. Never suppress emergency shutoff to stay under a test budget.

Stop immediately for unexpected traffic or target, leaked credentials, changed issue state, redirects, provider access outside the allowlist, unexpected acceptance, duplicate or missing charges, telemetry loss, exceeded CPU margin, insufficient headroom, clock drift, unexpected cost, or loss of shutdown authority. No automatic retries after uncertain writes.

## Closure and remaining gates

Stop admissions first, disable the temporary URL independently, verify denial and no alternate ingress, revoke only campaign credentials, remove temporary secret bindings, and compare production version and routes with the baseline. Verify no real capabilities or Dropbox operations occurred. Preserve sanitized counts, checksums, result codes, residual resources and unresolved failures. Discard private temporary secrets. If shutdown cannot be verified, notify the maintainer immediately and keep the campaign stopped. Leave the temporary Worker disabled and inventory it and its namespace for separate Gate I removal. No deletion authority is requested.

Return a pass, fail, or insufficient evidence per gate. This screen excludes real Dropbox OAuth, writes, connected Mac verification, full LAN and SSH submissions and final Free-plan qualification. Before Gate J, reconcile historical production counters and ambiguous issue transfers under specific read authority, qualify any outstanding service limits, verify the signed Mac build and both producer paths in a separately approved controlled campaign, and confirm rollback to closed issues with PINs preserved. No additional storage-risk decision is needed for the accepted ADR-027 scope.

## Historical pre-start record · 20 December 2026 UTC

The owner approved revision 1 with an explicit hold on starting the clock, deployment, and live testing. No window start has been assigned. The seven-day unused approval limit applies. Private approval record and digest inventory stored separately. A received start must be checked against the original approval time.

Run `bash Development/CloudflareQualification/q810/offline.sh` from the repository root to reproduce the [isolated build](../../../Development/CloudflareQualification/q810/offline.sh). It extracts only the two pinned source blobs, wraps the handler in a lexical fetch scope, and builds two byte-identical modules under sandbox-exec network denial. A fresh independent output directory reproduced SHA-256 `f93cdbb512f1e258e2107c20969cc15e0faa6b4ff366544f4daa7f63347a7719` for the 33,254-byte candidate. The private SHA256SUMS inventory digest is `62d9dc69235767ef095d804b9b20532a465786531c22af42f849fa016d24fadf`. Recheck the complete inventory before use. The [disabled template](../../../Development/CloudflareQualification/q810/config.json) contains no account, route, secret, or live issue number. Do not deploy it as an active configuration.

The local workerd driver ran the bundled handler with a synthetic object binding, SQLite storage, and a mock-only outbound service. The first stop test interrupted before dispatch. After synchronizing against the provider and removing cross-request promise sharing, the final harness verified an in-flight stop without runtime exceptions. The full sequence produced five mock GitHub reads, one issue grant, four PIN charges including two injected failures, and ten simulated link operations. The separate stop test added one mock lookup. Zero unexpected provider dispatches. Invalid credentials, expiry, host and phase mismatch, budget exhaustion, changed start time, driver disconnect, telemetry loss, oversized responses, redirects, and replay were exercised. No external measurements were made.

The fixed [sequence](../../../Development/CloudflareQualification/q810/plan.mjs) uses seven E probes including stop and post-stop denial, then 25 F operations plus stop. This is below the planning estimate. No extra requests to fill the budget. The [operator module](../../../Development/CloudflareQualification/q810/operator.mjs) requires a private runtime configuration and a measurement callback. Per-action evidence must include Worker and object CPU separately, precision and a clear safety review. The driver stops if evidence is absent. The pinned handler runs inside the test object so timing covers the wrapper and object arrangement only. Race work shares an invocation. This cannot certify the production performance distribution. No synthetic evidence may stand in for live measurements. A lost in-memory fixture PIN ends the run without recreation. Keep the operator stop and independent URL disablement available through closure.

Before E, record the Gate C findings and private runtime manifest. Confirm the exact origin, UTC limits, issue identities, fresh distinct secrets through approved bindings, account headroom, and safe telemetry source. Verify the deployed module against the frozen digest and check the actual binding isolation before any F action. The mock runtime cannot demonstrate those external facts.

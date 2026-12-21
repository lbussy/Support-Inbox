# Q810 revision 14 · Telemetry notices and version verification

**Closed. The deployment and Screen baseline below is spent. No restart on this build. See [R15](phase-8-1-10-qualification-r15.md) for the replacement.**

The corrected December 20 run started at 23:13:23 UTC and closed at 23:26:44 UTC. Both handoffs, grant verification, and prior module checks passed. E stopped at query.noticeShape after the authenticated probe. No CPU evidence was accepted. The stop was acknowledged, both OFF modules verified, ingress denied independently, both grants revoked and verified absent, and production unchanged. F did not start. Screen now showed eight requests, zero errors, and 20.48 kB. The next baseline needs 13 core and 12 ingress records and the R14 stopped counters. See the private ledger for exact identities.

### Immediate grant verification for the next build

The offline build below supersedes R5 scheduling for both grants. Use the current UTC minute at plan creation for not_before, converted to the displayed timezone. Submit as soon as scope and the exact planned JSON are verified and the supervisor releases the single click. The prior form review deadline remains an upper bound only. Never require submission before not_before. Verify each grant once immediately after private transfer. Require active status, distinct IDs, exact timestamps, and the original expiry. No sleep, polling, or retry. Dashboard acceptance of a start already in the current minute remains unverified. Stop and reconcile if the dashboard or API refuses the plan.

### Historical procedure
 [R13 closed](phase-8-1-10-qualification-r13.md#r13-closeout). Require fresh approval and an explicit start for one coordinated C, E, F window. No production activation. Follow [R12](phase-8-1-10-qualification-r12.md) and [R13 transport safeguards](phase-8-1-10-qualification-r13.md#changes) with the replacements below. Use generated R14 modules, R14 prompt titles and fresh `Q810R14-<start-ms>-S` and -O labels. Never reuse a supervisor, receipt, ledger or secret.

## Findings and changes

The R13 collector rejected every nonempty messages array, even with HTTP 200 and success true. Replaying a synthetic success notice reproduces query.messagesPresent. No notice text was retained, so its actual meaning is unknown.

[The R14 build](../Services/Cloudflare/q810-r14/derive.py) accepts absent, null or empty messages and up to eight simple success notices. Each must have a safe nonnegative integer code and a short message matching OK, success, request successful, query completed or query executed. The last two may end in successfully. Optional type must be info. Unknown fields, warnings, other wording, malformed records and private material stop the run. Report query.noticeShape, query.noticeContent or query.noticePrivacy without provider text. Nonempty errors remain fatal. Independently require success, complete unsampled same-account results, privacy, four matched events, correct versions, timing and CPU evidence for each measurement. Never infer qualification from a notice.

R13 dispatched the core OFF POST at 21:57:58.701 UTC and the version read at 21:57:59.096. HTTP 404 with code 10071 followed at 21:57:59.283. The dashboard later showed the allocation. Delayed visibility is plausible but unproven. After each successful deployment POST the private adapter now [waits three seconds](../Services/Cloudflare/q810-r14/propagate.mjs) with the existing guard each second. Check deployment history and bindings before reading the exact module once. No delay before emergency stop or ingress disablement. A failed module read reports module.read separately from version.identity or module.digest. Stop and contain on failure. Continue independent closure checks for both targets. No retries or deadline extensions.

## December 20 R14 closeout and browser correction

The 22:37:03 UTC window closed at 22:42:44 UTC. C passed. The browser session reassigned a phase variable, but earlier callbacks still saw C. Fifteen E actions accrued against C. The callback refused the E debit for Done before the first transfer, producing handoff.dismiss. This was a local accounting failure. The scripts grant was revoked before validity and verified absent after reload. No second grant, management request, deployment, probe, telemetry read, or F activity occurred. Production 912b77bb remained at 100% with the same routes. Reconciled C/E/F/closure charges were 16/16/0/7 including a conservative E slot. No authority carries forward. The R13 history and stopped-state prerequisites remain in force.

### Required browser entry point for the corrected build

Use only the manifest-verified [browser-window.mjs](../Services/Cloudflare/q810-r14/browser-window.mjs) from the fresh private directory for dashboard actions. It wraps the inherited dashboard, inventory, and paired handoff readers. This replaces the callback wiring in earlier instructions. Keep one immutable binding to the returned object for the full window. Never redeclare a phase variable, recreate the receiver, bind a grant date from an earlier plan, or install separate Next, Done, or cleanup counters. Use fresh rendered locators for each action.

1. Create `const ui = browserWindow(tab, account, start)` once with the dedicated tab, verified account, and frozen start. C includes the four reserved reference and fixture actions. Record those once in the private ledger. Use `ui.owner()`, `ui.tokens("C")`, `ui.reconcile("C", [])`, and `ui.evidence("C", key, namespace)`. Read and verify each resulting view as before.
2. After C passes and scope freezes, call `ui.advance("E")`. Require `ui.snapshot().phase === "E"` before any E action. Use `ui.tokens("E")` and `ui.reconcile("E", expectedNames)` for account navigation and inventory. Use `ui.form(locator, method, value)` for each ordinary click, fill, check, or press including Tab. Pass each role's own plan explicitly to all date, review, and submission steps. Never use form for final issuance.
3. For each grant, follow the inherited picker, review, and release safeguards. Require the supervisor's single-submit release and bind the correct empty private prompt using `bindPrompt(app, plan.role)`. Call `await ui.issue(plan, createButton, sink)` once. This owns the final click, private transfer, and any unlabeled Done and Next actions for both roles. Require success and independent supervisor acknowledgement. For a directly labeled result still open after acknowledgement, dismiss once with `ui.form(doneButton)`. A refused debit reports handoff.budget. Treat any failed or uncertain submission or transfer as spent. Stop and reconcile immediately.
4. After verified E acceptance and F authorization call `ui.advance("F")`. Pass the explicit active phase to evidence, tokens, reconcile, reload, visit, and control. Use `ui.visit(phase, url)` only for previously authorized account routes and `ui.control(phase, url, locator, method, value)` for approved non-token controls. Keep all safety checks and independent reserves. The helper counts dashboard actions only, plus the four C reservations. Management, probes, telemetry, and byte charges retain their existing independent accounting.
5. On any stop or normal closure enter `ui.advance("X")` directly from the active phase. Use `ui.cleanup(locator, method, value)` for account grant revocation actions, `ui.reload("X")` and `ui.reconcile("X", [])` for refreshed absence, and the X evidence methods for shutdown and production comparison. Record `ui.snapshot()` at checkpoints and failures in the private ledger. End with `ui.advance("closed")`. If the session is lost, stop admissions and use the independent shutdown procedure with conservative accounting. Never reconstruct a window to resume work.

The [phase tests](../Services/Cloudflare/q810-r14/browser-window.test.mjs) and [paired fixtures](../Services/Cloudflare/q810-r14/paired-window.inc) exercise retained callbacks, all four budgets, expired windows, overlapping actions, single-use submission, both dialog roles, direct labels, paged fallback, denied debits, and independent closure. These are offline fixtures. Both handoffs subsequently passed live with the original scheduled start times.

## Admission and reuse

Apply [Gate C](phase-8-1-10-qualification-r12.md#gate-c) and the [paired grant procedure](phase-8-1-10-qualification-r12.md#r12-private-handoff-for-both-roles) including the dedicated session, one separately authorized time.cloudflare.com UDP/123 exchange, one-second bound, three issue reads, owner shutdown, account reconciliation, production comparison and rollover reserves. Recover from UI rendering faults only within the ledger. Stop on missing or conflicting safety evidence.

Require the pinned Screen namespace, core association and Q810-r2 instance with six requests, zero errors and 20.48 kB over a covering interval including December 20 through R13 closure. Last observed activity was 21:57:56 UTC. Set priorClosure and priorEOnly only after confirming containment and E-only use. The missing R13 OFF module proof must be obtained during E preflight before any Worker write.

Require one complete inventory of three to ten rows, both original isolated Workers, OFF bindings, no secrets, logging or exposure, original creation windows, and every historical module, deployment time and 100% allocation. Verify distinct full version UUIDs and the ordered account and prefix commitment `a056fad29f11bd2b28d10ea317911103040e868eaea7539c0c024538f92ea855`.

| Target | Total | Newest OFF on Dec 20 UTC | Previous E | Older records |
| --- | ---: | --- | --- | --- |
| si-q810-r2-core | 11 | 800669bb at 21:57:58 | 613a194c at 21:56:09 | R13 baseline of nine |
| si-q810-r2 | 10 | 37e44fb4 at 21:57:57 | 7f00a71e at 21:56:11 | R13 baseline of eight |

The newest two core modules require the R13 digest, followed by two R11/R12, two R10 and five original modules. Ingress is unchanged. Bind PRIOR to 6 on the active core only. Require the exact schema, empty sealed table and nine predecessor rows before the first authenticated probe writes any r14 counters. Require start 1797784723000, r7.start 1797792113000 and r13.start 1797803204000, each with matching E and Estop equal to one. Reject r11 rows, incomplete stops, extra keys, consumed state or over 1 MiB. No reset, migration or exploratory calls.

Preserve the ten-second pre-driver guard, denial and measured E acceptance before F. Stop on safety failures, contain, verify denial, revoke and verify absence of both attempted grants, compare production and record charges and new histories. Any deployment invalidates this baseline.

## Unchanged ceilings

Keep the [R12 allocations](phase-8-1-10-qualification-r12.md#limits-and-authorization-boundary) and all inherited individual limits. Seven-day unused authority expiry, four hours total, deadlines 60/120/210/240 minutes, actions 80/160/80/96, and 4/4/12/4 MiB for C/E/F/closure. E/F/closure retain 60/40/50 management and 100/40/46 dashboard slots. Four additional module reads use two spare E slots and two saved by combining repeated E inspections with mandatory pre-write identity reads. No spare E management calls remain. No transfer between phases. Twice-remaining reserves, production headroom on both UTC dates, and zero incremental spend.

Seven E controls and independent denial within ten probes and two telemetry reads. Keep 25 F operations plus stop within 100 requests, ten GitHub reads, 26 F telemetry reads, 29 private invocation pairs, and 116 expected events. Five active PINs, one issue grant, five PIN grants, twelve simulated links, and 1 MiB logical state. Only previously accepted IP and nonsensitive metadata in private logs for seven days. No historical queries, Dropbox operations, real submissions, paid changes, production writes, Gate I, or Gate J.

## Reproducible offline preparation

Run `bash Services/Cloudflare/q810-r14/offline.sh` from the checkout. Verify SHA256SUMS against `1a35fd1c31fa9de8bb5a71992cc31dc93cc9366e7ecb5797d696e3cfe21beeca` and verify every entry. R14 core SHA-256 is `1c6472293054f45f8fd2b45d0ff7ec36f1708351a76a1a5dcea540f5287c45b0`. Copy only manifest-listed files and SHA256SUMS to a fresh 0700 directory. Never run the synthetic mock tree.

Verify the [R12 private source digest and entries](phase-8-1-10-qualification-r12.md#offline-evidence-and-preparation) and copy only groups.json and Q810Input.app. In the private directory run `python3 adapter.py /private/tmp/Q810-r12-source.Wrx0QU0N/manage11.mjs 1a35fd1c31fa9de8bb5a71992cc31dc93cc9366e7ecb5797d696e3cfe21beeca`. Require manage14.mjs SHA-256 `99a6b717eed23cfb0ebe192557045d3ecbac6caf58d71b844ea0a8a9e93d0f03`. Run `node manage14.mjs` without arguments for offline payload validation. Private inputs are temporary. Restore and reverify missing inputs offline before a restart.

Offline simulation used 60/28/16 E/F/closure management calls. Tests cover 110 gate rejections, 45 transport faults, both grant handoffs, telemetry notices and incomplete results, a changed route before mutation, failed historical, staging and closure reads, and 36 local workerd checks. Live notice compatibility, propagation time, module identity, SQLite contents and CPU remain unverified.

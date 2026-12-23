# Q810 revision 11 · Telemetry and stopped object recovery

**Window closed in Gate C on 20 December 2026 UTC. No authority carries forward.** Require fresh owner approval and explicit start for C, E and F. Stop at the first failed prerequisite. Production activation remains excluded.

## Gate E diagnosis

The [R10 closeout](phase-8-1-10-qualification-r10.md#revision-10-restart-and-closure--20-december-2026-utc) records a successful protected probe and HTTP 200. The collector stopped before accepting CPU evidence. The single query.response assertion covered elapsed time, strict success and two optional collections. About twelve minutes had elapsed against a 120 minute E deadline. Expiry looks unlikely. The raw response was not retained and the exact failed predicate is unknown.

Offline replay against the old collector reproduces this failure with null errors, null messages or both. [R11 telemetry](../../../Development/CloudflareQualification/q810-r11/telemetry.mjs) accepts absent, null or empty arrays for these two collections only. Require explicit boolean true success, completed non-dry same-account results, complete unsampled data, four matching events, privacy, request pairing, versions and valid CPU evidence. HTTP status alone never qualifies.

Keep the fixed failure code and bounded numeric context only. Distinguish query.expired, query.successMissing, query.successType, query.unsuccessful, query.errorsType, query.errorsPresent, query.messagesType and query.messagesPresent. Separate result, run, events, status, account, sampling and continuation failures. Never print provider text, raw responses or secrets. Preserve the primary failure through emergency stop. Report closure failures separately. Never retry a query or advance without evidence.

## Execution contract

Inherit the [R10 contract](phase-8-1-10-qualification-r10.md#execution-contract) including independent complete three to ten row inventories, the single permitted missing-label search, isolation checks, shutdown and revocation. Use the [dedicated tab navigation procedure](phase-8-1-10-qualification-r10.md#dedicated-session-navigation--outside-the-campaign). The following rules replace earlier generation, history and predecessor instructions.

1. Apply the [UTC rollover procedure](#utc-rollover-procedure) before starting the checks. Use the [Gate C clock procedure](#gate-c-clock-procedure) for the single reference exchange and three public reads. On authorized start repeat all C checks in a fresh private 0700 directory with a fresh clock and verified dedicated owner session. Build the pinned R11 output. Prepare fresh prompts and manage11 from the bounded R10 procedure with R11 pins, fresh secrets and labels `Q810R11-<start-ms>-S` and `Q810R11-<start-ms>-O`. Never run an earlier adapter or reuse a receipt. Rehearse masked handoff before issuance. Retain generated inventory.mjs qualify, sole raw readInventory handler and bindInventory.
2. Verify the same disabled Worker pair, Screen namespace and Q810-r2 object identity. Reconcile the covering usage interval with four requests, zero errors and the last displayed 20.48 kB. Require priorRequests 4, priorEOnly true, priorClosure true and noAlternateIngress true from actual evidence. Never substitute the closeout for fresh checks.
3. Capture exactly seven core and six ingress deployment pins newest first. Verify all in E before staging, including unchanged target creation windows, bindings, routes, caller isolation and namespace. On 20 December 2026 UTC the newest core OFF and E records were at 18:53:36 and 18:52:09 and ingress OFF and E at 18:53:34 and 18:52:11. Preserve the earlier nine pins. Check each module by position against the following SHA-256 values.

| Module | SHA-256 |
| --- | --- |
| Core newest two | ab352454eb8cbaa6c4dcdd4ac6e68cad22bcb1cababa4a870ca15c1b19428cb1 |
| Core older five | 07a8fe7e3572a541986aca6b5a669e066e66dc3ebf829353de047eb978884c68 |
| Ingress all six and successor | c4e112bf165afe6333aa9da95b168c85b3351cd83c74568b6ed7fabee43b0b92 |
| R11 core | 2203055bbb411c33e69e9f5ffdfce2d342bbfced07b06ff9387a626c6b79c937 |

4. Only the first authenticated E probe may establish [stopped state](../../../Development/CloudflareQualification/q810-r11/predecessor.mjs). Require the original screen and sealed schema, empty sealed table, at most 1 MiB and exactly six prior rows. Require start 1797784723000 and r7.start 1797792113000 with E, Estop, r7.E and r7.Estop each one. R10 used the r7 keys. Preserve every charge. Require no existing r11 keys and a strictly later start. Use only fresh r11 counters. No reset, migration, replacement, repair or discovery probe.
5. Require measured E success, stop and independent denial before F. On failure stop progression and execute the applicable independent closure, grant reconciliation and production comparison. Record consumed charges and new history before considering any further revision.

## Unchanged limits

All [R8 limits](phase-8-1-10-qualification-r8.md#limits-and-offline-evidence), [administrative allocations](phase-8-1-10-qualification-r4.md), individual payload caps, CPU thresholds, and privacy rules carry forward. Seven-day unused approval expiry, one four-hour window, no extension or retries, twice-remaining reserves, and zero incremental spend. C, E, F, and closure retain 80/160/80/96 administrative actions, 4/4/12/4 MiB, and deadlines of 60/120/210/240 minutes. E, F, and closure retain 60/40/50 management slots and 100/40/46 dashboard slots. Four additional historical module reads fit inside E. No additional probes, telemetry reads or endpoints.

Keep seven E controls and independent denial within ten probes and two telemetry reads. Keep 25 F operations plus stop within 100 requests, ten GitHub reads, 26 F telemetry reads, 29 private invocation pairs, and 116 expected events. Keep five active PINs, one issue grant, five PIN grants, twelve simulated links, and 1 MiB logical state. Only the accepted qualification IP and nonsensitive metadata may remain in private logs for seven days. No credentials, PINs, diagnostic content, historical log queries, real submissions, Dropbox access, paid changes, production changes, Gate I, or Gate J.

## Offline evidence

Run [offline.sh](../../../Development/CloudflareQualification/q810-r11/offline.sh) from the checkout with Bash. Two network-denied builds produced identical SHA256SUMS digest `063db8fcc02f91a53e01f62e1ea76b7ae537b56cd8b595050f56b5ab80d0749a`. Verify every entry and this digest before use.

The local tests exercised prior-generation SQLite state, local RPC, telemetry replay, redacted failure and emergency shutdown. Negative cases included SQL NULL keys, extra indexes, prior F charges, altered starts, generation swaps, partial results and sampling. All 47 history and prior-count rejection cases passed alongside 83 inventory and 54 payload mutations, 24 roster orders and 64 independent inventory size pairs. Mock management used 51 E calls plus two grant checks and one subdomain read (54 of 60), 28 of 40 F and 16 of 50 closure.

### Follow-up adversarial review

The collector rejects partial or sampled results, continuation headers and ambiguous pagination metadata. It checks integer measurement and count tokens before accepting parsed values. Fractional or exponent spellings of those fields stop at query.number, even when JavaScript would round them to integers. Serialized event objects and arrays undergo bounded recursive privacy checks. Malformed or ambiguous structured text stops qualification. These conservative checks can reject unfamiliar provider formats. Keep the fixed diagnostic and stop without replay.

Both gates retain the independent containment check requirement until denial succeeds. A false result or exception leaves the flag set through closure. New regressions cover all four cases and a separate historical version identity mismatch. The harness requires explicit workerd success markers, the complete local scenario count and fixture dispatch accounting. Two clean runs passed after the last repair with unchanged Worker digests and management counts.

Live response compatibility, current history, isolation, stopped state and CPU measurements remain unverified. No live work during preparation.

## Gate C closeout · 20 December 2026 UTC

Started at 19:05:53 UTC. The checkout and pinned network-denied build verified in a fresh private directory. The dedicated tab lookup failed. Browser inventory showed zero in-app tabs, so the verified owner session could not be bound. This does not establish whether the login expired. Stopped without navigation, retry or session substitution. No Worker, namespace or stopped-object reuse verified. No grants, provider requests, probes, telemetry, deployments or production changes. E and F did not start. No remote cleanup required. Verify a dedicated owner tab before requesting a fresh start.

## Restart closeout · 20 December 2026 UTC

Started 19:07:18 UTC. Stopped in Gate C by 19:09:42 UTC. The checkout, pinned build, dedicated owner dashboard, private payload preparation, masked rehearsal and three public issue reads (13,543 bytes, clock difference under one second) passed. The December 20 Screen row showed four requests, zero errors and 20.48 kB. The overview identified si-q810-r2-core_Screen. The unfiltered dashboard showed four of four applications. Seven core deployment timestamps and the newest 100% allocation matched.

The ingress deployment check timed out waiting for visibility of the first exact 100% text match. Browser diagnostics identified a hidden span. This does not establish an allocation change or a provider fault. No retry. Ingress history, complete Worker isolation, namespace reuse and the stopped object remain unverified. E and F never started. No grants, management API calls, mutations, probes, telemetry queries, Dropbox operations or production activation. No remote cleanup needed. Dedicated tab retained. No authority carries forward.

## Earlier visibility procedure · Superseded by the two-section check

On 20 December the dedicated WsprryPi ingress page exposed multiple 100% spans. The first had zero width and height. A page-wide first-text visibility wait can time out even with a visible allocation button.

For both qualification Workers verify the selected tab, account, exact Worker and deployment path. Use the deployment data rows and wait once within the existing deadline for the unique visible active row. The verified locator is

```js
const rows = page.getByRole("row").filter({has: page.getByRole("cell")})
const active = rows.filter({has: page.getByRole("cell", {name:"100% Ready", exact:true})})
await active.waitFor({state:"visible", timeoutMs:15000})
```

Require exactly one such row with a visible 100% button. Require all seven core or six ingress rows visible, Ready, with unique version pins matching the accessible rows in order and the existing UTC windows. Only the newest may have an allocation and its version must match the Active deployment summary. Stop on ambiguity, split traffic, inconsistency, missing evidence or timeout. Never select the first global percentage, refresh or retry. Preserve the existing budgets and API verification.

Read-only readiness confirmed all six ingress versions and timestamps. The newest alone showed 100% Ready and matched the active summary. Repeat from fresh evidence on authorized restart. No clock, grants, probes or deployments. No change to the pinned build.

## Restart at 19:16:03 UTC · 20 December 2026

Stopped in C. Checkout, fresh pinned build, private payloads, synthetic masked transfer, three fixture reads (13,543 bytes) and clock agreement passed. Dedicated WsprryPi tab verified. Four application names matched the unfiltered rendered and accessible lists. Daily usage showed 82 requests and 16 observability events. The December 20 Screen row showed four requests, zero errors and 20.48 kB with the expected core association. The namespace overview was accessible.

The scoped ingress active row became visible and the page scope matched. The subsequent combined allocation assertion failed before the per-row checks. It grouped row count, parsed identities, uniqueness, newest allocation, active summary match and button visibility. The specific predicate was not recorded. No timeout or evidence sufficient to conclude traffic changed. No retry or use of earlier observations. Neither Worker history nor namespace and stopped-object reuse qualified. E and F did not start. No grants, management API calls, probes, telemetry queries, deployments, Dropbox operations or production changes. No remote cleanup. Dedicated tab retained. Fresh authority required.

## Two-section deployment check · Outside the campaign

The deployment table can load before the active summary. On the core page all seven rows and the 100% Ready button appeared while the Active deployment section still had no version. This reproduces a failure of the old summary comparison. The earlier ingress stop did not retain its failed predicate, so the exact cause there remains uncertain.

For the next authorized C window use the [read-only dashboard verifier](../../../Development/CloudflareQualification/q810-r11/dashboard/deployment-history.mjs) in the dedicated browser session. This supersedes the single-row wait and combined assertion. Keep the same scope, budgets, single navigation and stop rules. After confirming the tab and account and following each exact dashboard deployment link, call deploymentHistory with that tab, the verified account root including its trailing slash and the exact qualification Worker name. Do not run the old combined check. The verifier performs no navigation or refresh. It shares one 15-second wait budget across the deployment table, unique active row and separate Traffic % summary header. It checks the summary version and percentage, row counts, visible and accessible versions, allocation, Ready status, unique pins, timestamp agreement and role-specific windows. On failure record only the Worker role, fixed check code and optional one-based row number. Stop without retry. Keep successful version lists private for the fresh C receipt. Never use a readiness result as that receipt.

The dedicated session verified all six ingress and seven core rows on fresh navigation. All thirteen prefixes were distinct. Each newest row alone had 100% Ready and matched the active summary. The core result also matched the settled view. The [offline regression tests](../../../Development/CloudflareQualification/q810-r11/dashboard/deployment-history.test.mjs) exercise delayed summary loading and nineteen rejection cases per Worker. These dashboard helpers are outside the pinned build. No campaign clock, credentials, probes, Worker changes or production activation.

### Follow-up assessment

Read the rendered Traffic % cell by its unique header and require a single summary row with the same version as the newest deployment. A percentage in Error rate cannot substitute for traffic. Require a complete UTC millisecond timestamp within each existing history window, including the fractional second at the upper boundary. Recheck the table count and scope before returning. Report summary.traffic, summary.versionDrift, table.drift or the row-specific time.format and time.upper failures as applicable.

Both Workers passed the additional read-only checks with unchanged pins. Run `node Development/CloudflareQualification/q810-r11/dashboard/deployment-history.test.mjs` separately from the pinned harness. Two full network-denied builds after assessment reproduced the approved manifest. Gate C still needs fresh observations and Gate E must establish module, isolation and stopped-object evidence.

## Restart at 19:22:30 UTC · 20 December 2026

Stopped at Gate C clock verification. Checkout, dashboard helper regressions, pinned build, private payloads, dedicated tab identity and masked synthetic rehearsal passed. Three public fixture reads returned the expected states (13,543 bytes). Local receipt time minus the whole-second HTTP Date was 1,010 ms, 268 ms and 531 ms respectively. The ad hoc fixture reader incorrectly used a 5,000 ms cutoff and dispatched the second and third planned reads after the first exceeded the inherited one-second threshold. No retries. Timestamp granularity and transit time prevent attributing this to actual clock drift. The first observation did not establish the required bound. Correct the reader before any fresh start.

No fresh Worker, namespace or stopped-object verification. No grants, Cloudflare management requests, probes, telemetry, deployments, Dropbox operations or production changes. E and F did not start. No remote cleanup. Dedicated tab retained. No authority carries forward.

## Gate C clock procedure

**Offline revision only.** The [reader](../../../Development/CloudflareQualification/q810-r11/preflight/clock.mjs) replaces the retired HTTP Date comparison. Fresh owner authorization must include exactly one Gate C read-only SNTP exchange with Cloudflare at `time.cloudflare.com:123/udp`. The previous scope did not include this endpoint. No fallback, second server, system time adjustment, or change to the Worker egress allowlist. Without that authority stop before dispatch. This check protects the one-second telemetry and credential margins. It imposes no synchronization requirement on operators submitting bundles.

Reserve the four existing public fixture and clock actions inside C before starting the reader. Charge one for the clock and one per planned issue GET. Count all control bytes inside the unchanged 4 MiB cap. Reserve 48 outbound bytes and up to 65,507 inbound UDP payload bytes even on malformed input, plus three 98,304-byte fixture body ceilings and control overhead. Only a 48-byte response is accepted. The UDP client uses one IPv4 peer selected by normal hostname resolution. The server sees the source IP and timing metadata. No account ID, issue data, secret, or local timestamp is sent to the time service. Cost remains zero. All prior stage, action, time, traffic, privacy, and closure limits still apply.

After fresh approval and explicit start, copy the reader to the private supervisor and verify its separate SHA-256 pin. Call `await gateC(start,"time.cloudflare.com:123/udp")` once with the frozen start in epoch milliseconds. Require ok strictly true. Step zero is the clock. Steps one through three are the unchanged fixture GETs. Stop on the first failure, including missing permission, transport failure, deadline, ambiguous evidence, or malformed data. No retry, process reconstruction, or GitHub clock fallback. Retain only fixed codes and bounded numeric evidence. The supervisor must enforce single use across processes.

The five-second exchange timeout is independent of the ±1,000 ms acceptance bound. Require a synchronized version 4 server reply, a valid stratum, an echoed random request value, and ordered nonzero reference, receive, and transmit timestamps in the campaign era. Include the entire local exchange, including name resolution, and reject wall-clock jumps against monotonic elapsed time. For local send S and receipt R, server receive A and transmit B, and uncertainty U, the local-minus-reference interval in milliseconds is [S − ceil(A) − U, R + 1 − floor(B) + U]. U includes reported precision, half the absolute root delay, root dispersion, and an additional 15 microseconds per second of reference age. No symmetric transit assumption is required. Every endpoint of the interval must be within ±1,000 ms. A disjoint interval gives clock.outside and a straddling interval gives clock.uncertain. Both stop before any fixture GET.

SNTP here is unauthenticated. The connected peer and random request value help reject unrelated or replayed packets. They cannot exclude an on-path forgery or a bad server clock. The comparison screens local time against this reference only. Keep independent credential checks, deadlines, and per-invocation telemetry checks. UDP reachability and provider response compatibility remain unverified.

The [network-denied tests](../../../Development/CloudflareQualification/q810-r11/preflight/clock.test.mjs) covered 8,624 timing combinations, boundary offsets, asymmetric paths, stale and malformed data, late callbacks, redacted errors, fixture failures, and replay. Two full offline builds reproduced the approved deployment manifest. The reader and its tests are separate from that bundle.

Reader SHA-256 is `849367b7acd8c4ee34dc15d510c714e10536f52fd59e083db83ff6d7502d0d42`.

## Historical HTTP clock restart at 19:31:23 UTC · 20 December 2026

Stopped in Gate C at step 1 with `clock.uncertain`. The checkout, pinned network-denied build, and separate clock reader digest verified. The first planned public fixture request took 760 ms to headers. The possible local-minus-reference interval was [−979, +1282] ms, outside the required containment within [−1000, +1000] ms. This does not establish actual drift. The reader stopped before accepting the first fixture body or dispatching either remaining read. No retries. No browser access, Worker or namespace verification, object probes, grants, Cloudflare management calls, deployments, telemetry, Dropbox operations, or production changes. E and F never started. No remote cleanup required. No authority carries forward.

## Restart at 19:35:07 UTC · 20 December 2026

C passed. The approved single Cloudflare time exchange took 88 ms with an offset interval of −81 to +29 ms and 10 ms reference uncertainty. Three public fixture reads totaled 13,543 bytes. The pinned build and reader, masked rehearsal, dedicated owner session, Free reserves, seven-day retention, isolation, route controls, two permission previews, and private receipt passed. The four applications included the existing pair with seven core and six ingress versions and a single newest 100% allocation each. The existing Screen namespace showed four requests, zero errors, and 20.48 kB.

E stopped before the first grant review. The Start and End text boxes showed 2026-12-20 13:43 and 17:34 CST respectively with End focused. Apply stayed disabled until the click deadline. The reason is unknown. No retry. Canceled the form and closed the private prompt. The supervisor reported scripts review hold, zero submissions and zero management calls. The account inventory confirmed no Q810 credentials. Both Workers remained OFF with no secrets, logging, active URLs, previews, or custom routes. A preliminary ingress settings read was inconclusive and the fully loaded settings table confirmed OFF. Production active version, 100% allocation, and routes matched. Conservative charges were 76 C, 24 E and 20 closure. No deployment, probe, telemetry query, Dropbox operation or production activation. F never started. API module and binding verification and the stopped-object probe remain pending. Dedicated session retained. No authority carries forward.

## Grant date picker · Verified outside the campaign

On December 20, the dedicated WsprryPi account session reproduced the disabled Apply button with both valid strings displayed and End still focused. Moving focus out of End with Tab enabled Apply without changing the values. In the scripts rehearsal an initial permission click also left zero permissions selected. A checked selection resolved that separate blocker. A date displayed in the textbox alone does not establish a committed range.

Use this procedure for both fresh Gate E forms under the existing single-attempt, deadline, and action limits. Charge every navigation, focus change, field entry, and selection before dispatch, including Tab. Keep the same phase ledger through all helpers. Stop on any failed prerequisite. Never repeat submission.

1. Verify dedicated tab identity, exact HTTPS dashboard account and route, rendered WsprryPi identity, and Account API tokens dialog. The settings page may have a generic browser title. Never rely on the title alone. Use the account-level Create token link to open a blank custom policy. The final Create token button is a separate, consequential action.
2. Use the current supervisor plan, fresh generated label, and fresh Gate C group pins. After permission search settles, require one matching checkbox in the intended group. Use check rather than toggle. Require checked state and one selected permission before opening Custom and again after applying the range. Require Workers Scripts Edit (reviewed as Workers Scripts Write) or Workers Observability Read as applicable. No extra grant or template.
3. Convert the two planned UTC instants to the displayed picker timezone for those dates. Never hard-code a local offset. Fill Start as yyyy-MM-dd HH:mm, press Tab, fill End, then press Tab out of End. Verify both values and timezone and require Apply enabled. Click Apply once. Wait for the picker to close and the chosen range to appear pressed on the underlying form. Check Review token is enabled.
4. Review the exact account, label, and single permission in the human summary. Compare the raw JSON Payload with the frozen supervisor plan and full issuance guard, including exact not_before and expires_on UTC values. Stop on mismatch or missed validity deadline. Do not reuse rehearsal labels, windows, receipts, or permission IDs. Gate C permission previews remain unsubmitted. Only a separately authorized Gate E with the supervisor's single-use release may proceed beyond review.

The following December 20, 2026 UTC windows were synthetic examples. The shared expiry simulated the 239-minute rule from a hypothetical 19:42 start minute. The observability start simulated the later second-role preparation. No campaign start was assigned.

| Unsubmitted account permission | Start UTC | Expiry UTC | Result |
| --- | --- | --- | --- |
| Workers Scripts Write | 19:46 | 23:41 | Exact JSON match, canceled |
| Workers Observability Read | 19:50 | 23:41 | Exact JSON match, canceled |

Both reviews matched their individual permission groups, account, labels, and empty conditions. Back to edit and Cancel returned to the same one-entry inventory after each preview, with no Q810 labels. No credential issuance, management calls, deployment, or restart. The dedicated tab remains on Account API tokens. Future live windows must be recalculated from the new supervisor plan.

## Restart at 20:32:49 UTC · 20 December 2026

Stopped at the first Gate C window check. The four-hour deadline would be 00:32:49 UTC on December 21, crossing the daily reset. The [inherited same-day prerequisite](phase-8-1-10-qualification-r5.md#gate-c--read-only-preparation) and issuance guard require both endpoints on the same UTC date. No shortening or automatic restart. No time query, fixture reads, dashboard access, grants, management calls, probes, deployments, or production changes. No reuse verified for this window. E and F did not start. No cleanup required. A new owner start is needed after reset, with fresh covering usage evidence for the existing namespace.

## UTC rollover procedure

This replaces the R5 same-day restriction for R11 only. A provider reset does not extend the campaign. Keep one absolute UTC start and the original 60, 120, 210, and 240 minute deadlines. Keep all administrative, request, byte, storage, and closure charges through the entire window. Never reset counters or take credit for a quota refresh.

In C reserve twice the remaining workload plus production headroom against observed limits. For a window spanning midnight, carry the entire measured usage forward conservatively, using the same or lower confirmed limits and including production reserve for both dates. Never assume a reset frees capacity. Count persistent storage continuously. If either budget cannot be supported, stop. After verification only, pass reserveDays in the private top-level handoff beside account, scripts, observability, and view. Use the ordered UTC dates of start and start + 14,400,000 ms − 1 ms as YYYY-MM-DD strings. The generated issuance guard rejects missing, duplicate, stale, or reversed coverage for a crossing. A deadline exactly at midnight excludes that instant.

Reconcile remaining reserves at the existing phase checkpoints. If the date changes before further admissions, verify headroom in the new interval within the existing dashboard budget or stop and contain. Keep both intervals for prior Screen usage if required. Never use a daily zero as evidence of an empty object. Preserve the independent closure reserve on both sides of the boundary. Keep grant expiry at floor(start to minute) plus 239 minutes, carrying the full UTC date through the local picker and JSON verification. Never add a day manually.

Two network-denied builds reproduced the new manifest. The stopped 20:32:49 example, a one-millisecond crossing, exact midnight, year rollover, leap day, both grants, stale expiry, replay, and deadline checks passed. Worker artifacts and the separate SNTP reader remain unchanged.

## Rollover restart at 20:37:08 UTC · 20 December 2026

The owner approved the revised window through 00:37:08 UTC. Gate C stopped at account token inventory. The rollover build, one 79 ms clock exchange (−61 to +40 ms), all three public fixtures (13,543 bytes), and masked handoff passed. The dedicated tab showed four applications, seven core and six ingress versions with 100% on each newest version, disabled qualification Workers, prior Screen usage of four requests, zero errors and 20.48 kB, unchanged expected bindings, and ample displayed Free reserves without crediting a reset. The active administrator check passed.

The operator asserted the exact previous one-entry pagination text immediately after the Create token link became visible. That assertion failed. The specific table state was not retained. Neither a changed count nor incomplete loading is established. No retry. The previous count alone is not a requirement. A subsequent procedure should wait for a complete settled inventory, reconcile pagination and campaign names without depending on an unrelated token count, and distinguish loading from a conflicting grant.

Charged 26 C actions. No grant form opened, credential issued, management request, probe, telemetry query, deployment, or production change. E and F did not start. API verification and stopped-object reuse remain pending. Dedicated tab retained. No remote cleanup required. No authority carries forward.

## Account token checks

Use the [token inventory helper](../../../Development/CloudflareQualification/q810-r11/dashboard/token-inventory.mjs) instead of the fixed one-entry check, including after canceled previews and during reconciliation. Wait for the inventory range or explicit empty state, independently of the Create link. Verify account, empty search, and complete rows. Follow Next only if needed and charged within the existing dashboard budget. Stop on missing evidence, inconsistent pagination, or unresolved Q810 names. Compare only expected campaign names, initially none and none after revocation. Never open unrelated tokens. Never reuse an earlier total. During cleanup retain the independent grant reconciliation procedure even if a conflict is detected.

The dedicated account view showed a complete unfiltered page with no Q810 labels. No forms opened or credentials issued. The [offline tests](../../../Development/CloudflareQualification/q810-r11/dashboard/token-inventory.test.mjs) cover changing unrelated counts, conflicts, pagination, filters, and incomplete evidence.

## Restart at 20:45:16 UTC · 20 December 2026

Gate C passed. Verified the rollover build, clock (89 ms, −76 to +35 ms), three fixtures (13,543 bytes), masked rehearsal, daily reserves across both dates, owner, retention, two canceled scope previews and count-independent token inventory. Verified seven core and six ingress deployment records, disabled Workers and Screen association with four prior requests, zero errors and 20.48 kB.

Gate E stopped after a single management grant submission. The date picker and reviewed UTC window passed. The transfer selector required a dialog, but the success overlay used alertdialog. The private handoff failed before acceptance. No retry, observation grant, management requests, deployments, probes, telemetry or F operations. The single matching grant was deleted and absence verified after reload. Both Workers remained OFF without secrets, logging, or exposure. Production version, allocation and routes matched. No Dropbox activity or production activation. Conservative charges were 70 C, 30 E and 20 closure. Authenticated reuse and stopped-object verification remain pending. No authority carries forward.

## Private grant handoff · Both roles

Use [grant-handoff.mjs](../../../Development/CloudflareQualification/q810-r11/dashboard/grant-handoff.mjs) in the dedicated browser adapter in place of the dialog-only selector. Keep one receive function from grantHandoff(tab, account, start) for the entire window. Never rebuild it to retry. The adapter does not submit a Cloudflare form, change permissions, or verify credential validity.

1. For each released role in order, bind the current local Q810Input app with bindPrompt(app, role) before the authorized click. Require a non-null sink for that role. Keep the existing pre-click policy comparison, single-use charge, and supervisor authorization.
2. After the one submission, call receive(role, reviewedName, sink, remainingMs) once within the existing deadline. Match either visible dialog or alertdialog, accept repeated rendering of one value, and reject competing values, wrong labels, ambiguous overlays, scope changes, and replay. Never print a creation page, raw exception, or transfer value. Preserve the existing private channel and action accounting.
3. Only a true ok result permits checking the independent supervisor receipt. Require the supervisor's private receipt acknowledgement, distinct grants, and scheduled verification before proceeding. On any failure stop, close the prompt, and reconcile and revoke attempted grants independently. Never retry issuance or transfer.

Offline [synthetic tests](../../../Development/CloudflareQualification/q810-r11/dashboard/grant-handoff.test.mjs) cover all four two-grant dialog combinations, nested and sibling containers, 116 negative cases across both roles and both dialog types, account drift, prompt changes, order, and replay. Require a creation notice specific to the token or reviewed grant name. Recheck the deadline before writing and submitting the secure field and after transfer. A late or uncertain result requires reconciliation even if Submit was clicked. The browser adapter is separate from the pinned deployment bundle. No live credentials or provider calls were used for this repair.

For the offline supervisor check, copy the verified R11 offline build's `grants/` directory and both `grant-handoff*.mjs` files side by side in a fresh private temporary directory. Run `node grant-handoff.test.mjs --paired` there with networking disabled. Synthetic fixtures exercise successful receipt and a separate stop at each failed transfer. These checks do not verify live dashboard wording or native accessibility output.

## Restart at 20:55:37 UTC · 20 December 2026

Gate C stopped at the 15-second exact-text wait for Variables and Secrets on core Settings. The underlying cause was unconfirmed. The pinned build, clock, three fixtures, rehearsal, four-application inventory, Screen usage, both histories and allocations, and production allocation passed. Conservative charge 20 C actions, zero E, F, and closure. No credentials, management calls, deployments, probes, or production changes. The window closed. [Revision 12](phase-8-1-10-qualification-r12.md) replaces the duplicated dashboard checks.

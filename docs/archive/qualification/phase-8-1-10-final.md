# WsprryPi final assessment · Request 1

**[Historical assessment · No-Go](#result).** The owner subsequently accepted [both exceptions](../../decisions/ADR-027.md#controlled-activation-exceptions) for [controlled Gate J](phase-8-1-10-gate-j.md) only. Resolve the two open questions from [readiness request 1](phase-8-1-10-readiness.md#result). Keep Gate J on hold. The signed Mac reader, migration rehearsal, [R19](phase-8-1-10-qualification-r19.md#accepted-closeout), and [delivery](phase-8-1-10-delivery.md#delivery-results) are closed. Do not repeat them.

## Historical authorization · spent

> Approve and start WsprryPi final assessment request 1 for Gates B and C, with D and F limited to one conditional in-place writer refresh. Stay within the documented limits. Recover from UI failures only. Stop on safety failures. No submissions, deployment, production activation, or remote deletion.

Under [Section 21](../../implementation-plan.md#21-external-execution-authorization-gates), B covers local analysis and offline simulations, C covers read-only evidence, and D and F cover only the existing writer if the conditions below hold. Approval alone grants no risk exception. Start once within seven days of approval, only on explicit instruction. Allow 90 minutes from the first operational action, reserving the final 15 minutes for closeout. No automatic restart.

## Dropbox writer

1. Use the WsprryPi Cloudflare owner session or existing scoped read access. Compare the active issuer version, allocation, policy, closed issue configuration, and encrypted binding names against the readiness record. Use only sanitized change metadata and retained deployment records to trace the writer grant from the [last verified production transfer](phase-8-1.md#live-invitation-verification). Distinguish unchanged names from proof that the same credential survived. A successful transfer with a temporary grant proves nothing about renewal.
2. The reviewed [issuer](../../../Services/Cloudflare/src/direct.mjs) charges before refresh. Never invoke its submission routes. **Expect zero Dropbox calls.** Permit one refresh only if a previously established private facility can demonstrably use that exact production binding in place. Require verified account, registration, and scope provenance, no public route, no automatic retries, no other outbound calls, no logs of sensitive data, and no persistent changes. If any condition is unproven, skip the exchange. No new facility or deployment.
3. If eligible, permit only one POST to api.dropboxapi.com/oauth2/token for the existing WsprryPi Support Intake App Folder writer. Require a valid short-lived bearer result and no replacement refresh token. Check identity and scopes when returned, document omissions, and reject discrepancies. Discard the access token in process and record expiry. Never reveal, copy, export, or locally retrieve the writer secret. No new consent, access expansion, link creation, shared revocation, or reader access. On rejection or ambiguous issuance stop without retry and report possible outstanding access.
4. Without a fresh result, report the strongest dated evidence and the exact remaining uncertainty. Present an explicit owner decision on accepting historical evidence for the first renewal or retaining the hold. Do not imply that approving this assessment accepts that risk. If renewal fails after a future charge, keep the charge and local export, reconcile the pair, and require maintainer review before any replacement PIN.

## Resource limits

- Collect aggregate WsprryPi account totals for the last seven complete UTC days and today separately. Prefer exact daily buckets, peak hour, and burst evidence. Include unrelated workloads only in aggregate. Identify coverage, timestamps, units, plan ceilings, and any gaps. Reuse prior results where applicable. A rolling total is insufficient for a peak-day claim.
- Check retained **aggregate** candidate measurements by build, operation, execution environment, and sample count. Compare Worker and Durable Object separately. Apply [Section 7.2](../../implementation-plan.md#72-engineering-acceptance-thresholds) to relevant operations with maximum CPU below 10 ms, p95 at most 7 ms, and p99 at most 8 ms. Account for rounding, errors, and missing samples. Exclude control probes, mixed older versions, and local timing from candidate qualification. R19 measured functionality. If matching samples are absent, state that directly. Do not create traffic to fill the gap.
- Use the existing [resource baseline](../../implementation-plan.md#7-cloudflare-free-capacity-model) and account evidence. Model observed peaks and twice those peaks, then calculate break-even rates for the new paths independently of historical demand. Include rejected and repeated attempts, PIN guessing, one GitHub lookup per valid automatic attempt, one refresh and up to two links per charged pair, object calls, subrequests, CPU, duration, SQLite rows and storage, errors, and throttling. Subtract shared background use without counting the old issuer twice. Identify the first limiting resource and the assumptions that could change it. Do not infer zero demand from closed intake.
- Model the observed 60-request anonymous GitHub allowance with full, partial, and exhausted availability. The Mac observation cannot establish the Worker egress allowance. Use offline provider doubles to verify lookup refusal or timeout denies the issue before charging and leaves independent PIN operation available. No live GitHub queries or submissions. Carry forward the reader polling estimate without opening the Mac app. Preserve [ADR-027](../../decisions/ADR-027.md) and existing resource controls.

## Hard limits and closeout

| Resource | Maximum |
| --- | --- |
| Existing Cloudflare owner dashboard | 24 read-only actions including UI recovery |
| Cloudflare programmatic access | 30 read-only control or aggregate analytics requests, no ledger queries |
| Dropbox | One conditional writer exchange, 32 KiB response body maximum |
| Combined programmatic traffic | 16 MiB including control data, excluding ordinary interactive dashboard assets |
| Private local scratch | 512 MiB outside Git and sync |
| Incremental spend | $0 |

Use one private ledger. Reserve time, actions, requests, and response bounds before dispatch. Count failures and pagination. No redirects, secret displays, raw logs, payloads, script exports, new administrative credentials, paid services, or changes to monitoring. Providers may observe IP, timing, and nonsensitive metadata. No E, G, H, I, J, or K. No new services or public exposure. No production mutations, new grants, account-space checks, remote deletion, signing, publication, commits, or pushes.

Stop on owner request, identity or configuration drift, unexpected prompts, secret exposure, uncertain side effects, unexpected traffic, insufficient budget, or loss of the closure reserve. An unavailable historical report is an evidence gap. Continue independent safe analysis within scope. Close temporary views, discard transient credentials and scratch, and retain only private redacted evidence. Report actual usage and separate verified, historical, unmeasured, and failed results. Return No-Go for an unresolved safety failure or unmet requirement. Identify any specific residual-risk decision separately. Neither a favorable recommendation nor an exception activates production.

## Result

**21 December 2026 UTC · Closed, Gate J No-Go.** Started at 14:28:51 UTC. Approval is spent. Automatic admission remains off. No submission or deployment was performed.

### Writer decision

The [17 December production PIN delivery](phase-8-1.md#live-invitation-verification) verified both uploaded objects and their hashes. Deployment history subsequently shows multiple Wrangler versions on 20 December, most recently the SSH package update. The active allocation still matched the readiness baseline at 100%, beta mode, policy generation 9 and its documented expiry, the existing Inbox binding, and an empty manual issue map. Both encrypted Dropbox binding names were present. Deployment messages and unchanged names do not establish identical secret contents or continued Dropbox authorization.

No qualifying private in-place refresh facility was established. The only [writer call](../../../Services/Cloudflare/src/direct.mjs) follows consumption. Gates D and F were skipped. No rejection or token issuance occurred. The owner can explicitly accept uncertainty until first real renewal or retain the hold for separate verification. On first-use failure preserve the export and charge, stop further issuance under the recovery procedure, and reconcile before considering a replacement PIN. The reader and temporary delivery grants cannot settle this question.

### CPU and coverage

| Cloudflare dashboard interval | Isolated core | Screen object |
| --- | --- | --- |
| Rolling 24 hours | 29 RPCs, 1.9 ms CPU p99 | 29 RPCs, CPU p99 display 5.51, 621 rows read, 137 written, 2.47 GB-s |
| Rolling two hours around 14:30 UTC | 13 RPCs across two versions (10 and 3), 0.78 ms CPU p99 | 13 RPCs, CPU p99 display 17.83, 307 rows read, 89 written, 1.68 GB-s |

Both intervals showed zero recorded invocation errors. The object chart's extracted values lacked an explicit unit. The higher two-hour value warrants review, especially if measured in milliseconds. Neither interval isolates candidate operations from controls. The differing pooled percentiles cannot establish a maximum. No comparable per-operation maximum, p95, and p99 series was available. [Section 7.2](../../implementation-plan.md#72-engineering-acceptance-thresholds) remains unproven. The earlier production 2.6 ms Worker p99 covers the old policy. A favorable pooled average or percentile cannot clear this requirement.

### Capacity and failure boundaries

- Shared requests on 21 December were 224 of 100,000 at inspection. Doubling this partial count gives 448. The account billing view returned no daily series and observability ingestion was not a request counter. No reliable complete UTC-day totals for 14–20 December, hourly peaks, or burst measurements were available. The [prior seven-day totals and doubling exercise](phase-8-1-10-readiness.md#remaining-decision) remain descriptive only. No projection adds the old issuer traffic a second time.
- Use the [documented Free limits](../../implementation-plan.md#7-cloudflare-free-capacity-model). For each daily budget subtract same-window non-issuer consumption and divide by candidate cost per attempt. The following ceilings assume zero competing traffic. One accepted issue uses one Worker request, three object calls, one GitHub lookup, one writer exchange, and two link requests. Counting all seven downstream operations conservatively is below 50 per invocation. The two request ceilings permit at most 33,333 such grants/day before other constraints. A PIN issue-and-redeem cycle adds a creation call and skips GitHub, giving two Worker requests and four object calls, or at most 25,000 cycles/day before status checks, retries, and other constraints. A rejected replay still costs a lookup and can reach the object. A partial transfer can incur both link calls.
- Model the previously observed anonymous allowance as 60, 30, or zero available lookups per hour. Sustained for 24 hours these imply 1,440, 720, or zero attempts. At twice each positive rate, at least half the offered lookups lack budget. A burst can exhaust the whole interval early. These are scenarios, not a measured Worker quota. For issue-only traffic GitHub is the first apparent request bottleneck if CPU and storage fit. At 1,440 successful grants, 4,320 object calls would exhaust daily limits at averages of about 3.01 GB-s, 1,157 rows read, or 23.15 rows written per call. Index updates, cleanup, and competing workloads reduce margin. For 5 GB shared SQL storage, runway is remaining bytes divided by measured net growth per day. Neither that growth nor shared remaining storage was established. No sustained rate is certified.
- PIN guesses bypass GitHub. Five failures per source or ten globally in a rolling 30 minutes trigger refusal. Throttled requests still consume Worker and object capacity. The reader estimate remains 864–37,440 Dropbox metadata operations per 288 complete scheduled scans, before other discovery, wake, and renewal calls. At two retained files per grant with an initially empty folder, 4,096 pairs reach the file ceiling and grant history already lacks a terminating short page. Actual runway depends on existing files, pagination, and retention.
- Network-denied checks against the current issuer with a synthetic provider and disposable SQLite passed for GitHub 403, 429, 503, timeout, 404, and redirect. Six lookups produced no ledger initialization or downstream calls. An invalid synthetic PIN reached independent guess accounting without GitHub or Dropbox. No successful grant, link, or submission was simulated or requested.

### Closeout

Charged 22 of 24 dashboard actions including closing the temporary tab. Zero programmatic Cloudflare, GitHub, or Dropbox calls, zero programmatic traffic bytes, and no new credential exposure. Ordinary dashboard assets are excluded. Scratch measured 76 KiB before disposal. No incremental cost, production change, account-space check, or remote deletion. No CPU exception or writer risk acceptance was granted. Any change to the acceptance criteria or additional measurement requires a separate decision.

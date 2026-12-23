# Q810 revision 18 · Submission workflows

**Revised handoff and upload checks prepared offline.** R18 needs fresh owner approval and a separate explicit start for one C, E, and F run in the dedicated WsprryPi session. No production activation. Use the [R17 procedure](phase-8-1-10-qualification-r17.md) with the changes below. R17 stopped before any write because Screen showed 16 requests after R16 shutdown. No R17 credentials were issued. The prior object state remains the R16 stopped state.

## December 21 run and revised handoff

The first R18 window started at 12:28:32 UTC. Gate C passed. Gate E stopped at `handoff.inventory` before the scripts token reached the supervisor. The exact grant was visible afterward. It was revoked and a fresh inventory confirmed both names absent. No observability grant, management API call, deployment, probe, or Gate F operation occurred. Production remained on 912b77bb at 100% with unchanged routes. Dashboard charges including the clock and fixtures were 19/14/0/6. The R16 stopped state remains the expected baseline.

This procedure replaces the inherited R12 handoff for both roles. Use a fresh start, directory, and ledger. Keep the initial owner and inventory check and the final revocation and reloaded inventory check.

1. Review the exact account, single permission, conditions, name, and UTC window. Bind the matching empty secure prompt and submit once through `browserWindow.issue`.
2. Transfer one distinct complete token from the visible creation dialog or alertdialog directly to that prompt. Missing labels and variations in success wording are acceptable. Stop for a conflicting label, ambiguous result, error, scope drift, or failed transfer. Never copy, print, snapshot, or persist the token.
3. Require supervisor acknowledgement and the existing single API verification of active status, distinct ID, and exact validity before proceeding. The reviewed policy supplies permission evidence. Dismiss the result after transfer using a charged form action as needed. Never wait for the token list to update or use it to authorize transfer. On uncertainty enter closure without resubmitting.

## What counts as success

Gate F replaces the R17 sequence with nine operations plus authenticated shutdown. Record each functional result before collecting CPU measurements. Report the three workflow results separately, even if a later step stops the campaign.

| Workflow | Required behavior | Completion in the private log |
| --- | --- | --- |
| Open issue | Two competing requests produce one bundle and receipt pair. The other request and a repeat are denied. | open issue |
| Follow-up PIN | A maintainer PIN allows another pair after the issue allowance is spent. Reuse is denied. | follow-up PIN |
| Direct PIN | A second PIN allows one pair without an issue. The case and artifact are recorded and the PIN is consumed. | direct PIN |

Use the race to verify a single winner under concurrency and the repeat to verify the allowance stays spent. Run race and repeat, create the first PIN, redeem it and reject replay, then create and redeem the direct PIN. Reject a closed issue and a pull request, then stop and verify independent denial. The broader failure and recovery scenarios stay offline.

Gate F allows five public GitHub reads, two PINs and six simulated upload links across three pairs. Ten telemetry reads including shutdown require 650 seconds of scheduled collection time, down from 1,690. Unused capacity cannot fund retries or extra operations.

The Worker exercises the issuer with simulated Dropbox responses. Each simulated link identifies its file path. Match both returned links to the grant for the observed GitHub ID or redeemed invitation, including the correct bundle and receipt suffixes. A stale pair from another submission fails. This gate does not transfer files, verify Dropbox delivery, link a case to a later GitHub issue, or activate intake. A functional result with pending telemetry remains valid evidence of behavior only.

## What changed

- **Gate C.** Use the R18 private directory, supervisor, prompt titles, and `Q810R18-<start-ms>-S` and `-O` labels. Keep owner, grants, capacity, privacy, shutdown, and production checks. Read active traffic from the deployment summary and Screen identity from its instance row. Rendering signals alone cannot establish either value. Verify the original namespace, Worker binding, Q810-r2 instance, storage, and zero errors. Omit `screen.requests` from the frozen scope. Dashboard totals are informational. Keep `priorClosure:true` and `priorClosedStop:true`.
- **Gate E.** Verify only the current 100% OFF allocations (core 2920a9e4 and ingress b2e9f220), code digests, bindings, and isolation. No archived module reads, history counts, or deployment timestamp windows. Verify each new version by full ID, code, and allocation before exposure. Bind PRIOR to `r16-stopped`. The first authenticated probe verifies the [R16 SQLite state](phase-8-1-10-qualification-r17.md#admission-and-reuse) before using fresh r18 counters. No reset or migration.
- **Telemetry.** Use invocation records for the isolated core and object. No application console messages are required or emitted. Require successful, correlated CPU measurements on both layers within the original margins. Reject conflicting evidence, missing CPU, privacy violations, incomplete responses, and resource overruns. No retries or historical queries. Keep the original 65-second collection intervals, independent denial, and explicit evidence acceptance.
- **Limits.** Retain [all individual and phase ceilings](phase-8-1-10-qualification-r17.md#limits), one separately authorized clock exchange, original deadlines, free-plan reserves, single-use enforcement, and zero incremental cost. Stop on safety failure. Revoke and verify both temporary grants, check both OFF deployments and disabled routes, and compare production during closure.

## Offline reproduction

Run `bash Development/CloudflareQualification/q810-r18/offline.sh`. Verify SHA256SUMS digest `f95c1095bf412ce27810800a00e439eaa61d1dc15d966d580ca3f5e3f7d4efdd` and all entries. Core SHA-256 is `a730715c51598fa9a124fc810acf66039fd92313c7877c32f144470bd242efac`. Ingress SHA-256 is `4634c2fb6b6dac438f5f2487c9d24a0e92c1a9e22cfd92e8076a8c2f9712324d`. Use only manifest-listed files and SHA256SUMS in a fresh 0700 directory. Never use the mock tree for live execution.

Follow [private source verification](phase-8-1-10-qualification-r12.md#offline-evidence-and-preparation). Copy only groups.json and Q810Input.app from that verified source. Run `python3 adapter.py /private/tmp/Q810-r12-source.Wrx0QU0N/manage11.mjs f95c1095bf412ce27810800a00e439eaa61d1dc15d966d580ca3f5e3f7d4efdd`. Verify manage18.mjs SHA-256 `b78508e366945490c89dd31654bf7c729bf2c793d7899ec6cba18b892a3148e7` and run `node manage18.mjs` without arguments. Restore missing inputs offline.

The existing offline suite passed with simulated management calls of 33/28/16 against E/F/closure limits of 60/40/50. Live provider behavior, actual object state, and CPU remain unverified.

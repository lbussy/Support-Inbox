# Phase 7.5.E3 · WsprryPi execution ticket

**[Revision 12 passed](#revision-12-outcome)** for Gate E functional controls only. The URL is disabled and the temporary credential was revoked. No further run is authorized.

## Revision 1

**[Stopped during staging](#live-result--16-december-2026-utc).** See the [Gate B operator review](#gate-b-operator-review--16-december-2026-utc). The previous action extension and credential do not carry forward. Use the [authorization plan](phase-7-authorization.md), [preflight record](phase-7-5-e2.md), and [ADR-023](../../decisions/ADR-023.md). This public copy omits identifiers. Complete the private fields below before requesting execution.

## Purpose and scope

The maintainer owns the account, emergency recovery, and teardown. Codex operates one control-only rehearsal on the WsprryPi Cloudflare Workers Free account. Verify admission, the stop latch, and independent shutdown. No benchmark or production qualification. Maximum incremental spend $0. No Dropbox access, diagnostics, uploads, beta issuer, personal account, QRSSMac, APT, DNS, custom routes, preview URLs, cron, paid services, Gate F, or infrastructure deletion.

Use only the [frozen module and template](phase-7-5-e2.md) with ordered manifest SHA-256 `b2c335d046b18af5946bb1723aede1ab76d3b78b93959aee5aecc8c7c5a7f7f5`. Recompute both input hashes and the manifest. Allow one new Worker named `wsprrypi-support-qualification`, one SQLite class and namespace `QualificationControl` with migration `e1`, and one singleton `wsprrypi-qualification-e`. Never overwrite existing resources. No additional account subdomain. The exact origin is HTTPS on that Worker name followed by a dot, the approved existing account label, and the workers.dev suffix. Match the full hostname before sending anything.

## Required private preflight

- Record revision, dated owner decision, operator, account ID, existing label, exact origin, first campaign timestamp, UTC start T, deadlines, owner reserve, and recovery contact locally outside Git and sync storage. Keep identifiers and credentials out of chat. No token values in the ticket. Verify the dashboard identity independently of Wrangler. A changed or unavailable target stops execution.
- The 16 December UTC snapshot showed Free, zero daily Worker requests and events, zero SQL usage, no Workers or objects, and an existing label. The previous credential had scheduled expiry at 01:14 UTC on 16 December 2026. Verify prior access ended. Obtain a separate Gate C refresh if stale or incomplete. Confirm no conflicts, alternate ingress, or unexpected usage, and verify the owner can disable this URL through a separate dashboard session even after token loss.
- Retain the [beta and storage holds](phase-7-authorization.md). Record outstanding liabilities as unknown unless reconciled. This build has no provider binding or outbound fetch and adds zero Dropbox exposure. Resolve the existing preflight reconciliation requirement or obtain explicit owner acceptance of isolation for this no-storage control run only. Never credit available capacity or relax the write hold.
- Before issuance, confirm a reviewed in-memory operator can verify, deploy, disable, and check the result without dropping the one-time value. Verify bounded request sizes, secret handling, and recovery locally. If new tooling or a changed candidate is needed, return to Gate B. No live trial to discover whether shutdown works.

## Telemetry decision

The existing preflight requires attributable operation, version, result, Worker CPU and wall time, object requests, duration, and SQL usage. Record precision, sampling, and latency. [Real-time logs](https://developers.cloudflare.com/workers/observability/logs/real-time-logs/) can expose headers and drop events. [Object metrics](https://developers.cloudflare.com/durable-objects/observability/metrics-and-analytics/) provide aggregate context. Neither establishes complete, safely redacted invocation evidence here. Keep persistent logging off. No raw tail, new analytics permission, or logging change under this ticket.

**Default hold.** Supply and approve a demonstrated redacted observation path meeting the existing requirements before deployment. If unavailable, the recommended alternative requires a separate explicit owner decision to amend the E-only evidence requirement. Under that amendment, use the exact deployed version, sequential client operation, status, response state, local elapsed time, route state, and existing dashboard usage before and after. Check for unexpected traffic throughout. Record missing or delayed metrics individually. Stop if traffic or headroom cannot be monitored. Client latency cannot establish Worker wall time. Report only functional results, leave performance unqualified, and require full telemetry before F. No amendment is assumed by approving a larger budget.

## Proposed replacement envelope

One UTC window beginning at the privately approved whole minute T, ending T+60 minutes, within one UTC usage day. Start only after the previous credential has expired or been verifiably revoked and with time for recovery before owner teardown on 11 January 2027 UTC and the original 28-day limit, whichever comes first. No reset of the campaign clock. Approval expires at completion, withdrawal, a stop condition, or deadline, whichever occurs first. Only reserved containment remains on a stop within the window.

| Work | Expected actions | Maximum actions | Maximum control KiB |
|---|---:|---:|---:|
| Identity, baseline, inventory, and recovery checks | 8 | 12 | 512 |
| Account token form, review, creation, and verification | 30 | 45 | 768 |
| Deploy, inspect version and bindings, and enable only approved URL | 9 | 15 | 1,024 |
| Sequential control requests | 4 | 4 | 64 |
| Usage, attribution, and evidence checks | 5 | 9 | 512 |
| Reserved shutdown, verification, and token revocation | 12 | 25 | 1,216 |
| **Total** | **68** | **110** | **4,096** |

On 16 December 2026 UTC the owner approved 110 total actions and a 4 MiB limit for programmatic API and probe traffic only. Expect at most 2 MiB of programmatic traffic. Count every dashboard interaction including navigation, typing, focus, retries, and confirmations, each management call, and each probe separately. Dashboard actions consume action slots only. Count programmatic HTTP requests and responses including headers. Reserve each call’s maximum before dispatch. Local inspection of already rendered state adds no network call. Charge activation and planned containment to their respective rows. On early failure, charge emergency containment to the shutdown reserve. No borrowing between rows. Preserve at least 25 actions, 1,216 KiB, and the final 15 minutes for shutdown. No blind retry of a mutation or probe.

Reserve at least four planned Worker requests and three object calls plus measured management overhead and owner reserve. One authorized probe, one stop, and one post-stop attempt can reach SQLite. Verify adequate SQL and duration headroom before activation. The table bounds operator traffic only. Unsolicited traffic can consume the remaining Free allowance despite early rejection. Stop on any unexpected traffic, cost, identity drift, missing required evidence, ambiguity, or loss of isolation.

## Execution sequence if approved

1. By T+20, use the existing WsprryPi dashboard session to issue one account-owned Workers Scripts Write token only. Verify the actual account, single permission, and distinct UTC timestamps in the JSON review. Set validity from T through T+55 minutes exclusive. Verify active status and expiry via the account token verification endpoint, then check subdomain and inventory. No global key, Wrangler changes, clipboard, disk, command arguments, or secret-bearing output. Hold the management credential in the operator process through confirmed shutdown. Close the one-time display after secure capture.
2. By T+30, prepare independent random 32-byte lowercase hex probe and stop secrets. Keep the stop secret with the operator and the management token out of the probe driver. Inject via secret bindings, never plaintext configuration or logs. Bind the verified account label, original campaign start, and access interval [T+30, T+40) in epoch milliseconds. Ensure complete bindings and disabled previews before exposure. Deploy the reviewed module with the URL disabled initially. Verify deployment identity, exact version, SQLite binding, control-only mode, no alternate routes, and disabled logging. If safe staged activation cannot be established, stop. At T+30 or later enable only the approved URL for the checks. Never enable if the full sequence and shutdown no longer fit. Initiate disablement by T+40 at the latest.
3. During the access interval send exactly four sequential, empty HTTPS POSTs, without redirects, to the pinned origin. Use a wrong key on `/probe` for empty 403, the probe key on `/probe` for 200 with state `control-only`, the independent stop key on `/stop` for 200 with state `stopped`, and the probe key again on `/probe` for empty 403. Require no-store responses. Stop on mismatch or timeout. No extra expiry probe. Use a 12-second maximum per call. Verify configured expiry against UTC and offline tests. A latched denial cannot independently prove live expiry.
4. Disable the URL immediately after checks or on failure, even if the stop call fails or access expires. Use independent management control, with the owner dashboard as fallback. Confirm disabled URL and previews, no alternate ingress, exact resource inventory, usage, and remaining exposure. By T+50, after disabling ingress, revoke only the newly issued management token through the dashboard and confirm inactive status. Discard all local secrets. Never revoke another token. If a result is ambiguous, reconcile before any retry. If no Worker was created, still revoke and verify the credential. Treat automatic expiry alone as unconfirmed revocation. If containment is uncertain, notify the owner immediately to disable the exact URL and previews in the dashboard, verify route state, and revoke only the new token even if the URL cannot be confirmed disabled. Preserve the unresolved state.
5. By T+60 report actual UTC times, counts, bytes, version evidence, results, observed usage, missing measurements, disabled state, credential disposition, and residual resources. Leave the disabled Worker, time-limited bindings, and namespace inventoried for separate Gate I removal by the owner deadline. Never reset the stop latch or reuse the namespace for a new campaign. No implicit restart.

## Owner decisions before execution

Confirm the private target and UTC window, reserve, independent dashboard recovery, no-storage isolation decision, and telemetry path or explicit functional-only amendment. Approve the revised 110-action ceiling, fresh account-only credential and its revocation, the bounded public exposure, four checks, and immediate disablement together only after preflight gaps are resolved. Record the dated decision privately.

## Gate B operator review · 16 December 2026 UTC

The owner directed execution of revision 1 and subsequently approved offline Gate B tooling. The offline review preceded the live run recorded below. The previous credential had a scheduled expiry of 01:14 UTC. In a separate owner-authorized action before the run, the operator matched its account, creation time, policy, and validity interval, revoked it, and confirmed the account token inventory was empty. The owner confirmed independent dashboard recovery and then advanced the window following revocation. The revised run is 00:46–01:46 UTC on 16 December. Use 00:00 UTC on 15 December as a conservative campaign lower bound from the documented first configuration day. The precise instant is unverified. This shortens the possible lifetime.

The [operator](../../../Services/Cloudflare/gate_e_operator.py) and [tests](../../../Services/Cloudflare/tests/gate_e_operator_test.py) implement the control sequence with a bounded direct HTTPS client and a supervised dashboard interface. The design uses [create Worker](https://developers.cloudflare.com/api/workers/methods/create/) with ingress off, [create version](https://developers.cloudflare.com/api/workers/versions/methods/create/) with deployment, and [edit Worker](https://developers.cloudflare.com/api/workers/methods/edit/) by ID. The operator checks the deployed version and bindings before activation, isolates the two bearer keys, and attempts containment and credential revocation on failure. The version and evidence returned by the operator are private. Keep the report out of Git. Use only aggregate, sanitized findings here.

Run the [network-denied test procedure](../../../Services/Cloudflare/README.md#gate-e3-operator). The nine offline tests include simulated request loss at every step, drift, timeouts, wrong bindings, redirects, malformed framing, operator interruption, token issuance uncertainty, budget exhaustion, and failed shutdown. Simulated API responses cannot establish actual Cloudflare field availability or semantics. The frozen Worker and template are unchanged.

**Accounting amendment.** Dashboard actions now consume one action and zero programmatic bytes. The operator counts direct HTTP bytes and reserves per-call ceilings. The shutdown reserve remains separate. Confirm the actual first campaign timestamp, private target, independent recovery session, owner reserve, current usage visibility, and prior expiry. The earlier token was revoked separately.

## Live result · 16 December 2026 UTC

**Stopped during staging. Gate E incomplete.** The window opened at 00:46 UTC following the owner's start instruction. The account had Workers Free, zero projects, no objects, and zero reported usage. The owner authorized the functional-only rehearsal with zero Dropbox operations. Beta liabilities remain unknown. The new temporary account credential was issued at 00:49 UTC. The account, expiry, subdomain, and empty script inventory checks passed. The API accepted creation of the disabled Worker and the version deployment request. The version identifier is private.

The first post-deployment Worker detail read returned HTTP 200 but failed the operator's structural checks. The second read during containment also returned 200 without establishing the expected state. The operator retained only the failure phase. It did not record which field differed. The checks cover identity, logging, URL, preview, and reference metadata. The [Worker detail schema](https://developers.cloudflare.com/api/workers/methods/get/) distinguishes several reference types. A nonempty reference is a possible explanation, unconfirmed. No deployment-list or binding read followed. The active version, complete bindings, admission, stop latch, and automatic expiry remain unverified.

The operator never requested activation. No probe, stop request, or programmatic route change was sent. In the dashboard the exact Worker showed both Production and Preview off, no custom domains or routes, and logs and traces disabled. The operator revoked the specific new token and refreshed the account token inventory to confirm it was empty. By 00:53 UTC the dashboard showed zero Worker requests, observability events, object requests, duration, SQL reads, SQL writes, and stored bytes. These are dashboard snapshots subject to reporting delay. No paid product was enabled. No Gate F activity occurred.

| Reconciled charge | Actions | Reserved programmatic KiB |
|---|---:|---:|
| Baseline, including focus allowance | 8 | 0 |
| Token and three verification reads | 21 | 144 |
| Staging | 3 | 144 |
| Probes | 0 | 0 |
| Final usage | 3 | 0 |
| Containment, dashboard checks, and revocation | 13 | 48 |
| Total | 48 | 336 |

Seven management requests accounted for 22,236 observed HTTP bytes. Dashboard steps were counted separately by the operator because the in-memory supervisor counted grouped confirmations, understating individual interactions. The table includes those interactions. Earlier separate revocation took six actions outside the new window. Even counting those, the combined charge is below 110. The scheduled access interval was never exercised. The run ended on the staging hold.

**Remaining inventory.** One disabled qualification Worker, its uploaded version with time-limited bindings, and one SQLite-backed QualificationControl namespace remain. No instance was invoked. The owner retains the 11 January 2027 UTC teardown deadline under separate Gate I authority. Do not delete or overwrite resources, repeat creation, or resume this ticket.

**Recovery.** Request a bounded read-only WsprryPi metadata review to identify the failing check, compare the private version, and verify bindings without retrieving secret values. Under Gate B, add per-check sanitized failure codes, realistic provider-response fixtures, and individual dashboard action accounting. Before any new Gate E run, review an existing-resource path pinned to the verified identity and namespace, fresh keys and time limits, and independent shutdown. The current empty-inventory operator cannot be rerun against this deployment.

## Read-only review and verifier correction · 16 December 2026 UTC

Gate C used the existing WsprryPi dashboard from 00:55 to 00:57 UTC. Six navigation and menu actions, zero programmatic API calls, zero probes, and no account changes. Browser transfer volume was not measured. No token creation, log inspection, clipboard use, or secret retrieval. The dashboard showed one active deployment with the expected eight-character version prefix and 100% allocation, a CONTROL binding, and a QualificationControl SQLite namespace. Both URL switches were off for the privately recorded hostname. No custom domains or zone routes were displayed. Worker logs and traces were disabled. Allocation describes version selection and does not establish public access.

The selected dashboard window could no longer be verified when opening Settings. The review stopped without reading setting values. The dashboard evidence does not establish the full active version ID, Worker ID, reference arrays, complete binding metadata, or exact cause of the earlier failure. No previously issued token remains available. Do not infer that a self-reference was returned.

Gate B reproduced a false rejection with a synthetic same-Worker reference. The old verifier rejected every nonempty reference collection and used the same check for shutdown. The [operator](../../../Services/Cloudflare/gate_e_operator.py) now checks disabled ingress independently from deployment readiness. It only permits a single Durable Object reference when both Worker identifiers and the namespace name match and the namespace ID agrees with the CONTROL binding. The namespace must remain stable across inspections. Unexpected domains, routes, other consumers, and ambiguous metadata still block activation. The [provider schema](https://developers.cloudflare.com/api/workers/methods/get/) describes references from other Workers. At this stage the same-Worker case was a synthetic compatibility hypothesis. Fixed diagnostic codes distinguish primary and shutdown failures without recording response bodies.

All 13 operator tests and 54 coordinator tests passed offline, along with the isolated workerd scenarios and frozen Wrangler dry run. The Worker and template did not change. The revised verifier has not processed live API metadata.

**Hold before resuming Gate E.** Use a separately authorized read-only metadata path to compare the existing Worker, deployment, and binding records privately. Retain only identifiers required for pinning in private storage and sanitized check outcomes in this repository. Do not broaden permissions or activate a route to diagnose this. Before another deployment, require a revised ticket and a tested existing-resource procedure. The first-run operator rejects nonempty inventory. The earlier access window and credentials cannot be reused. Gate F and Dropbox operations remain excluded.

## API metadata verification and recovery · 16 December 2026 UTC

Between 01:01 and 01:04 UTC the operator created one temporary WsprryPi account credential with Workers Scripts Read, verified its scope and expiry, and removed it immediately after inspection. The account token list returned to empty. The four programmatic GETs covered token verification, Worker detail, deployment history, and settings. Observed HTTP traffic was 8,598 bytes. The combined console and API count was 29 actions. No route, version, Worker, namespace, or binding changed. No probe was sent.

**Confirmed mismatch.** The live Worker returned exactly one Durable Object reference. Its Worker name and ID matched the Worker itself, and its namespace name and ID matched the approved class and CONTROL binding. The old blanket rejection of nonempty references necessarily rejects this response. The original response was discarded, so the new evidence cannot exclude another historical difference. The corrected verifier passed the live response. Both URL flags remained off, the origin matched, no alternate routes or foreign consumers were present, and logging checks passed. The only deployment matched the full private version identifier at 100%. All nine bindings passed the name, type, and applicable value checks. Secret values were not used for comparison. The private record holds the identity pins outside the checkout. No response bodies or token values were saved.

**Gate B recovery.** The operator retains empty-inventory behavior unless passed explicit private recovery pins and a new approval. It checks the original account, hostname, campaign, elapsed window, Worker ID, namespace ID, prior version, and binding metadata. Only a new version of the existing Worker may be submitted. No create, migration, namespace replacement, or latch reset is allowed. The original campaign clock remains in force. The [deployment list](https://developers.cloudflare.com/api/workers/deployments/methods/list/) must change from the sole original deployment to the new active version followed by the pinned original. The two inspections before activation must agree. Any ambiguous version write stops without retry.

Seventeen network-denied operator tests and 54 coordinator tests passed, plus the two workerd scenarios and frozen Wrangler dry run. Recovery was exercised only against synthetic responses. No live activation, stop latch, or expiry test occurred.

## E3 revision 2 · Proposed recovery ticket

**Approved for one run on 16 December 2026.** This is a one-run amendment to revision 1. Use the same operator, WsprryPi account, private origin, frozen manifest, financial ceiling, exclusions, operator deadlines, functional-only evidence, and shutdown requirements. Use a new 60-minute UTC window T with confirmed owner recovery coverage, after prior credential revocation. The owner authorized an isolated start at 01:09 UTC with emergency recovery coverage through 02:09 UTC. Require both URLs disabled, zero observed namespace usage, and no overlap of the credential-controlled probe intervals. The old probe interval ended at 01:26 UTC. The new interval is 01:39–01:49 UTC. No automatic retry or rollover. The owner remains responsible for separately authorized Gate I teardown by 11 January 2027 UTC.

1. Confirm Free-plan headroom, operating reserve, and no intervening changes or unexpected requests. Match the original private ticket, result, and metadata pins. Require an exclusive change window. If the records are unavailable, the old control state might have been used, or the exact target cannot be established, stop before writing.
2. Allow one new account-only Workers Scripts Write credential, revoked after containment. Check its validity and the account label. Replace the empty inventory check with the explicit recovery approval and three reads of the pinned existing resources. Verify the prior settings against the original window. Do not expose prior or new bearer values.
3. Replace the initial creation step with one fresh control version on the pinned Worker, preserving its SQLite namespace. No migration. Use fresh independent keys and bind the original campaign timestamp and the new window. Verify the new version and full deployment history twice. Stop on any mismatch. Keep previews disabled. Use the original four checks and immediately disable the URL. Confirm closure and credential removal, reconcile usage, and report failures independently.
4. Retain the 110-action and 4 MiB programmatic limits and row ceilings above. The expected recovery sequence uses 12 deployment actions instead of nine, for 71 expected actions total. Charge every console interaction individually, including grouped confirmations. Preserve 25 shutdown actions and 1,216 KiB. The new version remains inventoried with the previous version until Gate I. No Dropbox or Gate F operations.

## Revision 2 outcome

The second control version passed both metadata inspections. The Mac locked before activation, so the dashboard check could not complete. No activation or probes occurred. The operator confirmed the URL remained disabled. The prior token could not be manually revoked during the locked session. The next review confirmed its configured expiry of 02:04 UTC on 16 December 2026, consistent with the issuance verification. The dashboard still listed the expired entry. Its credential was neither captured again nor used.

## Revision 3 live result

**Stopped on the first control request.** The owner authorized one immediate retry on 16 December 2026 with emergency recovery coverage, an exclusive change window, and the same limits of 60 minutes, 110 actions, 4 MiB of API and probe traffic, and $0 incremental cost. No Dropbox operations, production activation, or Gate F. The run began at 11:51 UTC. Preflight showed Workers Free and zero reported Worker requests, events, object usage, and SQL activity. The two prior deployment identifiers, old settings, namespace, disabled URL, and disabled previews matched the private record.

The operator used immediate mode with a fresh ten-minute authorization interval beginning at version preparation (11:55:46 UTC). It uploaded one version without a migration and verified the three-version history, bindings, and namespace twice before enabling the URL. The supervisor refreshed dashboard counters automatically before activation and before the probe. No scheduled wait or human confirmation occurred between activation and shutdown.

The management API reported the exact URL enabled with previews off. The first empty POST to the pinned probe path used a deliberately wrong bearer. The required response was an empty HTTP 403 with Cache-Control set to no-store. The observed response was HTTP 404 with 17 bytes and no matching no-store header. The operator aborted without retrying. No valid probe, stop request, or post-stop probe was sent. The operator disabled the URL immediately and confirmed disabled production and preview flags through a fresh management read. It revoked the new token through the dashboard and verified its absence after refresh. The final dashboard showed zero requests and events. Dashboard reporting may lag.

The [control module](../../../Services/Cloudflare/src/gate-e.mjs) does not generate this 404. The response does not establish successful authorization denial or identify where the request was handled. No raw response, header, or credential was retained. Before another run, investigate route readiness and consider a bounded, unauthenticated readiness check with sanitized response classification. Require a new ticket before further traffic. Do not retry the expired window or count this response as a pass.

Recorded charges were 12 baseline, 22 credential, 12 deployment, one probe, six observation, and nine closure actions (62 total). Programmatic HTTP traffic was 48,003 bytes. The private run record retains the staged version ID and outcomes. One disabled Worker with three versions and the original SQLite namespace remains subject to the existing Gate I teardown deadline. No paid feature was enabled.

Offline tests cover immediate activation without a scheduled sleep, both prior versions, deadline enforcement, loss of monitoring, and an unexpected 404 followed by automatic route shutdown and credential cleanup. Future recovery must explicitly pin the new history and actual prior interval. The two-version input and scheduled-window reconstruction used for revision 3 cannot be reused unchanged.

## Revision 4 route readiness

On 16 December 2026 the owner requested a bounded readiness check and a Gate E rerun only. One 60-minute WsprryPi attempt began at 12:01 UTC. Keep the same frozen Worker, existing namespace, original campaign bound, emergency coverage, shutdown, and $0 ceiling. Verify the three-version history and actual prior interval, and require its end before issuing the version write. One new version, no migration. Keep production intake, Dropbox, and Gate F disabled.

The [routing documentation](https://developers.cloudflare.com/workers/configuration/routing/workers-dev/) describes the public URL. Cloudflare [documents propagation time for deployments](https://developers.cloudflare.com/workers/versions-and-deployments/version-overrides/). Neither that fact nor the earlier 404 establishes a propagation failure. Verify effective behavior from this client before presenting any bearer. Immediately POST an empty request with no Authorization header to the pinned probe path. Only an empty 403 with no-store permits the four control checks. Only readiness 404s may repeat, with fresh monitoring before each attempt, at most five requests in 45 seconds, and no fixed sleep. Stop on any other mismatch or failure. Never repeat a credentialed operation.

The revised 110 action limits are 12 baseline, 35 credential, 15 deployment, nine public requests, 14 observation, and 25 shutdown actions. Transfer 80 KiB from the credential allocation to the public checks, retaining 4 MiB total programmatic traffic. Account for each dashboard interaction separately. Capture only status, byte count, no-store match, duration, provider header presence, and a numeric provider error when the entire stripped response matches its error format. No raw headers or bodies.

### Revision 4 outcome

The Worker activated with previews off. Readiness attempt one returned HTTP 404, 17 bytes, and Cloudflare error 1042. Attempt two returned an empty, non-cacheable 403 on the same path without a configuration change. Cloudflare [documents 1042](https://developers.cloudflare.com/workers/observability/errors/) for a workers.dev URL without a serving Worker, among other cases. This is evidence of a transient routing gap from the test location. Revision 3 had the same status and length but did not retain the numeric error, so its exact cause remains unconfirmed.

The wrong-key rejection passed. The valid key also received an empty 403. The operator immediately disabled the route, verified closure, revoked the new credential, and confirmed its absence. No stop or post-stop request followed. The dashboard continued to show zero requests, which does not override the four directly observed responses. The operator accounted for 70 actions and 51,533 programmatic HTTP bytes. The existing namespace and four deployed versions remained. Only the control version changed. No migration, Dropbox operation, or Gate F test occurred.

The [workerd implementation](https://github.com/cloudflare/workerd/blob/main/src/workerd/api/global-scope.c%2B%2B) distinguishes an absent request body from a present, empty body. The operator had sent Content-Length even for a bodyless POST. The [isolated driver](../../../Services/Cloudflare/tests/gate-e-driver.mjs) reproduced a valid-key 403 with explicit zero-length framing followed by a 200 without that framing. No change was made to Worker body validation.

## Revision 5 corrected client

The owner authorized one additional Gate E attempt under the same envelope, emergency coverage, fixed manifest, automatic shutdown, and exclusions. The 60-minute ticket starts at 12:09 UTC. Preflight may proceed on the disabled Worker with the previous credential revoked and zero observed object usage. Check the full four-version history, original account, class, private namespace, and actual previous interval. The new version write is barred before the prior access interval ends at 12:15:57 UTC. Preserve the original campaign clock. No new Worker, migration, or namespace.

The operator now omits both Content-Length and Transfer-Encoding for the empty Worker POSTs. Management API body framing remains unchanged. Readiness retries only a matching 404 with error 1042. Redirects, missing monitoring, ambiguous responses, other 404s, and any control mismatch are terminal. Keep the same 45-second readiness deadline, maximum five attempts, four single-shot checks, and 10-minute outer access bound.

## Revision 5 outcome

**Held on 16 December 2026 UTC.** The original Worker, namespace, and four prior deployments matched the private record. The fifth version used the same frozen module and namespace without a migration. Its access interval began at 12:16:21 UTC. Readiness succeeded on the first unauthenticated request in 0.294 seconds. The wrong key received the expected 403 in 0.245 seconds. The valid probe unexpectedly received 403 in 0.249 seconds. All three responses were empty with no-store. These are client timings. Stop and post-stop checks did not run.

Independent shutdown succeeded. The API confirmed both URL flags off and no alternate routes or domains. The temporary management token was revoked and its absence verified after refresh. The dashboard displayed zero requests before and after, so those counters cannot establish invocation counts or absence of other traffic. The operator accounted for 62 of 110 actions and 51,787 of 4,194,304 programmatic HTTP bytes. No Dropbox, Gate F, or paid service was used. Preserve the disabled Worker, five versions, and existing namespace pending separately authorized disposition.

The operator omitted request framing on the wire. This did not resolve the live failure. The offline framing reproduction does not establish what the edge delivered to the Worker. The same denial covers request shape, key and time validation, Durable Object checks, persisted state, and exceptions. Readiness confirms a serving denial response only. It cannot prove which version answered or that authorization succeeded.

Before another deployment, design and test a minimal diagnostic under Gate B that distinguishes these stages only after successful key verification, without exposing request data, credentials, or internal errors to unauthorized callers. Keep the body limits, fail-closed checks, and persistent stop latch intact. Recheck namespace usage and state assumptions before reuse. Any changed candidate requires a new manifest and separate live authorization. This ticket is spent.

## Revision 6 diagnostics

The owner authorized one diagnostic rerun starting 16 December 2026 at 12:23 UTC under the revision 5 limits and exclusions. Preserve all five previous version pins, the namespace, and the original campaign clock. No deployment before 12:26:21 UTC. The new ordered manifest is `3f2a958fdd2eb37d036003dbcdf8e180d45f7e771a38c19f8f71dbd528502d67`. Earlier digests describe historical versions only.

A denied request with the correct operation key, route, and active window can return a fixed X-Gate-Stage header for edge framing, object framing, dispatch, storage, or a stored interval mismatch. No exception details or request data are returned. A diagnostic does not authorize forwarding or change the pass criteria. A missing stage cannot identify the cause. No retries of authenticated checks.

## Revision 6 outcome

The offline suite passed 24 operator and 55 Node tests, both workerd scenarios, and the deployment dry run. The sixth version was staged without migration. The initial account usage display showed zero requests. The refreshed pre-activation counter showed six before any requests from this run. That matches the number of prior revision 4 and 5 responses with the Worker denial signature, but aggregate totals cannot establish attribution. The operator halted before enabling the URL. No readiness or control requests were sent. The valid-key denial remains unresolved.

The API confirmed both URLs disabled. The new token was revoked and verified absent. The final counter remained six. The operator accounted for 56 actions and 43,004 programmatic HTTP bytes. No Dropbox or Gate F work occurred. This ticket is closed.

For another authorized run, refresh and reconcile account usage before token creation. Use the verified starting count as a fixed baseline and stop on decreases or increases beyond requests sent. Never rebase during a run. Include all six prior version pins and preserve the original namespace and stop latch.

## Revision 7 outcome

The owner authorized one rerun with revised monitoring under the same limits on 16 December 2026 at 12:37 UTC. The six prior deployments and original namespace matched. The revision 6 diagnostic module was unchanged. For this run the operator fixed the refreshed baseline at six, allowed up to nine delayed requests cumulatively beyond baseline plus requests sent, and protected 10,000 daily requests plus nine for the run. Missing or malformed readings, excessive growth, and insufficient headroom fail closed. A lower sample does not lower the baseline or grant additional allowance. The console showed six throughout, including after shutdown. These aggregate samples cannot establish per-request usage.

Readiness passed on the first attempt. The wrong key returned an empty 403 without a stage. The valid probe returned 403 with the authenticated diagnostic `edge-framing`. This isolates the failure to the outer Worker's body presence, transfer encoding, or content length check before Durable Object dispatch. It does not identify which condition failed. Stop and post-stop were skipped. The independent shutdown confirmed both URL flags disabled and the temporary token was revoked and verified absent. Seven versions and one namespace remain. The operator accounted for 76 actions and 54,874 programmatic bytes. No Dropbox or Gate F activity occurred.

Local validation passed 26 operator tests, 55 Node tests, both isolated workerd scenarios, and the dry run. Next, test bounded verification of actual empty input even when the runtime supplies a stream. Preserve authentication before reading, strict rejection of payload bytes and ambiguous framing, and time limits. This ticket is spent.

## Revision 8 framing

The owner authorized one corrected run under the same limits. The ticket starts 16 December 2026 at 12:45 UTC. Validate the seven prior deployments, retain the namespace and original campaign clock, and forbid a new version before 12:49:55 UTC. Use the [revision 8 manifest](phase-7-5-e2.md#revision-8-empty-input-candidate), the revision 7 monitoring rules, and a refreshed baseline of six. No migration, Dropbox, or Gate F.

The Worker and Durable Object independently check the operation key before reading. Each rejects transfer encoding, a nonzero or noncanonical content length, or previously consumed input. For a present stream, require EOF on the first read within one second. Reject any chunk, timeout, or read failure. Recheck authorization after the read and before dispatch or mutation. A supplied zero length cannot override actual input.

Offline validation passed 26 Python and 59 Node tests, both workerd scenarios, and a network-isolated deployment dry run. Coverage includes a framed empty POST, a nonempty stop request, misleading length, cancellation, invalid keys, expiry during reads, and seven-version recovery.

## Revision 8 outcome

Readiness succeeded on the first request. The incorrect key returned an empty 403. The authenticated probe returned 200 and the exact control-only response, demonstrating successful framing validation and Durable Object processing. The single stop POST returned HTTP 404 with Cloudflare error 1042. No retry or post-stop probe followed. Readiness on one connection did not establish availability on the next. The error does not prove the underlying routing cause or the latch state.

The management API disabled the route and confirmed both URL flags off with no alternate routes. The temporary management token was revoked and verified absent. The usage display stayed at six. The operator accounted for 64 actions and 58,077 programmatic HTTP bytes. Eight versions and the original namespace remain. No Dropbox or Gate F work occurred.

Treat the singleton as initialized for this interval. The previous unused-namespace assumption is no longer valid. A new time window on the same singleton would conflict with its stored interval. Preserve its state and design a separately authorized recovery that tests stop and post-stop behavior without clearing the latch. This ticket is spent.

## Revision 9 continuation

The owner authorized one continuation beginning 16 December 2026 at 12:55 UTC under the same 60-minute, 110-action, 4 MiB, and zero-cost limits. No new version before 13:00:18 UTC. Pin eight prior versions, the existing namespace, the original campaign, and the revision 8 ledger interval. Preserve the earlier same-day count of six despite a lower dashboard reading. The dashboard showed one object request, five SQL reads, and four writes. The prior successful probe is the initialization evidence. No new namespace, migration, Dropbox, or Gate F.

The [candidate](phase-7-5-e2.md#revision-9-continuation) checks the stored campaign and interval separately from the new short-lived credentials. A continuation cannot initialize missing state or rewrite the stored interval. The original three-probe limit and irreversible stop latch remain in effect. A correct-key probe consumes the remaining allowance only if the row is active and already records at least one probe.

Only HTTP 404 with the exact trimmed Cloudflare error 1042 can use unspent readiness slots for a wrong-key check, idempotent stop, or post-stop denial. Never retry the positive probe. Recheck monitoring and time before each attempt, allow at most 45 seconds per logical check, reserve room for remaining checks, and keep the combined ceiling of nine endpoint requests. Other failures still trigger shutdown. All 27 operator tests, 61 Node tests, both isolated workerd scenarios, and the deployment dry run passed.

## Revision 9 outcome

The first unauthenticated readiness request received an empty no-store 403. The wrong-key check then received five consecutive HTTP 404 responses with error 1042, consuming every spare readiness slot. No positive probe, stop, or post-stop check followed. No authenticated operation reached the ledger from this run. The underlying cause of the routing failures and live continuation behavior remain unverified.

The management API confirmed the endpoint and previews disabled. The temporary token was revoked and verified absent. The refreshed usage counter showed 12 during and after the run. The operator accounted for 82 actions and 62,465 programmatic bytes. Nine versions and the original namespace remain. No migration, reset, Dropbox operation, or Gate F activity occurred. This authorization is spent.

The post-run local operator now verifies the revision 9 deployment window and the original revision 8 ledger window independently. A changed ledger binding prevents writes. All 28 operator tests, 61 Node tests, both workerd scenarios, and the deployment dry run passed. Investigate why independently established connections give different routing results before requesting another run. Do not infer endpoint stability from one denial or increase retry limits.

## Revision 10 outcome

The owner authorized one rerun beginning 16 December 2026 at 13:12 UTC under the same limits. The Worker manifest and revision 8 ledger pin were unchanged. [Cloudflare documents 1042](https://developers.cloudflare.com/workers/observability/errors/) for a workers.dev URL without a serving Worker. This control module makes no public Worker-to-Worker fetch. Previously the client closed each TLS connection and treated one readiness response as evidence for independent connections immediately after route activation. The operator now uses a bounded HTTP reader and keeps the ready TLS connection for controls. A 404 discards that connection. Ambiguous disconnects abort. This addresses the client assumption without proving provider propagation behavior or guaranteeing edge affinity.

The nine prior deployments matched. The version POST succeeded. The next history response had the same byte length as before the write and failed the expected count of ten. No response body was retained to prove whether it was the same list. The operator confirmed ingress disabled, revoked the temporary token, and verified its absence. Zero endpoint connections or checks occurred. The operator accounted for 43 actions and 36,628 programmatic HTTP bytes. No Dropbox or Gate F activity occurred. This ticket is spent.

The [deployment list API](https://developers.cloudflare.com/api/workers/deployments/methods/list/) defaults to ten entries. That does not establish the cause of this failure. The revised local verifier requests 20 and permits up to three extra staging GETs within the existing deployment budget only for an exact match to the previously verified version sequence and percentages. Full convergence remains mandatory. All 30 operator tests, 61 Node tests, two workerd scenarios, and the dry run passed. Reconcile the returned version ID and complete history before another write. Persistent connection behavior remains unverified live.

## Revision 11 reconciliation

The owner authorized one rerun beginning 16 December 2026 at 13:20 UTC. Retain the 60-minute, 110-action, 4 MiB, nine endpoint request, and zero-cost limits. No version write before 13:24:23 UTC. Preserve the revision 8 ledger and immutable campaign, the revision 9 Worker manifest, and the existing namespace. Start with a refreshed daily count of 12. No Dropbox or Gate F activity.

The dashboard displayed all ten expected version prefixes in order and revision 10 active at 100%. Both route flags were disabled. The independent pre-write API check requires every full version ID, ordering, and percentage to match. The verifier now records sanitized counts and match outcomes for every history read. Only an exact copy of the prior history can be retried during staging. A truncated new page, reordered entries, partial allocation, and persistent stale responses fail closed. Offline validation passed 31 operator and 61 Node tests, both isolated workerd scenarios, and the deployment dry run.

## Revision 11 outcome

The API returned the exact ten prior deployments in order at 100% each. Both staging and activation checks returned all eleven expected entries on their first reads. The prior discrepancy is reconciled. Its historical cause remains unknown.

On the first TLS connection, readiness returned the expected 403, then the wrong-key check returned 404 with error 1042. The second TLS connection received the expected wrong-key 403, then the valid probe returned 404 with error 1042. Both failures occurred on reused connections. Reconnecting between every request cannot fully explain these results. The positive probe was not replayed. Stop and post-stop checks did not run. Treat the ledger as potentially changed until reconciled.

The management API confirmed ingress disabled and the temporary token was revoked and verified absent. The operator accounted for 65 actions and 63,858 HTTP bytes. No Gate F or Dropbox operations occurred. This ticket is spent. The local recovery verifier now accommodates the eleven confirmed pins. All 32 operator tests, 61 Node tests, both workerd scenarios, and the dry run passed after this adjustment.

## Revision 12 standard client

The owner requested one deployment followed by testing. The 16 December 2026 ticket starts at 13:28 UTC with the existing 60-minute, 110-action, 4 MiB, nine-request endpoint, and zero-cost limits. The prior interval ends at 13:34:40 UTC. Retain the same Worker, namespace, original revision 8 ledger, revision 9 module, absolute campaign deadline, and ten-minute maximum access interval. Baseline usage was 12. No Dropbox or Gate F operations.

The operator uses Python’s standard HTTPSConnection to handle request framing, response parsing, connection reuse, and TLS verification. Separate management and Worker clients retain byte accounting and deadlines. Deploy once and keep one URL enabled across all controls until completion or a terminal failure. The operator keeps the original safety checks and independent management shutdown. The offline suite passed 33 operator tests, 61 Node tests, two workerd scenarios, and the deployment dry run.

## Revision 12 outcome

On 16 December 2026 the operator verified all eleven prior deployments and both twelve-entry checks after one deployment. The first two unauthenticated readiness requests returned HTTP 404 with error 1042. The third received the expected empty no-store 403. That connection served all four controls without further retries. The single endpoint remained enabled throughout those checks.

| Operation | HTTP | Observed result |
|---|---:|---|
| Wrong key | 403 | Empty denial |
| Valid key | 200 | control-only |
| Authorized stop | 200 | stopped |
| Same valid key after stop | 403 | Empty denial |

All four responses carried no-store. The original ledger remained in place and the stop latch is engaged. The management API confirmed the URL and previews disabled. The temporary token was revoked and verified absent. The operator accounted for 77 actions, seven endpoint requests, and 66,966 programmatic HTTP bytes. Dashboard counts moved from 12 at preflight to 15 before activation and 20 after shutdown. Aggregate readings cannot establish individual invocation counts.

Gate E functional checks passed. The run does not establish the cause of 1042, general route stability, upload behavior, or CPU qualification. No Dropbox access or Gate F work occurred. The disabled Worker, twelve versions, and namespace were retained at the end of Gate E. See [Phase 7.8](phase-7-authorization.md#phase-78-cleanup) for subsequent removal.

## Final local review

The operator now rejects a diagnostic error masquerading as an expected 403 and continues independent shutdown and credential revocation if local client closure is interrupted. The saved revision 12 evidence contained no diagnostic stages and confirmed disabled ingress and revocation. The Worker and its template did not change during this review. The corrected operator passed 35 network-isolated Python tests. All 61 Node tests, both isolated workerd scenarios, and the deployment dry run passed. No live operations were repeated.

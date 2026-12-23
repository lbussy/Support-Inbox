# Phase 7.5.E2 · WsprryPi deployment preparation

**Historical preparation record.** The original control candidate below passed offline tests. The [revision 9 manifest](#revision-9-continuation) identifies the module used for the [successful Gate E controls](phase-7-5-e3.md#revision-12-outcome). No account operation, remote binding session, or live invocation is authorized by this record. Keep the [Gate D write hold](phase-7-authorization.md#phase-745-isolation-assessment). The [intake adapter](option-a.md#phase-75-wsprrypi-only-rehearsal) remains a separate simulation.

## E1 evidence · 15 December 2026 UTC

This sanitized snapshot comes from the earlier read-only Gate C inspection. E2 did not refresh it. Daily usage rolls over at UTC midnight. Refresh the relevant evidence under separate permission before relying on it.

| Surface | Observation | Limit on inference |
|---|---|---|
| WsprryPi account | Workers Free, $0, 10 ms per request. Zero of 100,000 daily requests and zero of 200,000 observability events. No projects, Worker routes, or DNS records displayed. | Keep APT, DNS, TLS, production, and QRSSMac outside the experiment. No deployment rights or CPU precision confirmed. |
| Durable Objects | No objects. Zero requests, duration, SQL and KV storage, and SQL reads and writes. | A local SQLite trial cannot measure Cloudflare billing or headroom at deployment. |
| Private access | Dashboard reported Zero Trust setup required for Workers Access sign-in. | No private operator path confirmed. |
| Personal account beta issuer | Daily limit eight, empty issue map, one Durable Object binding. Two invocations and zero errors over 24 hours. Worker logs and traces disabled. | Invocation counts do not establish outstanding links. No access to secret values or submission contents. |
| Mixed-use storage | Dropbox Basic reported 104.3 KB used of 2 GB. | Rounded historical evidence only. No live capacity reservation. |

The local WsprryPi issuer reference at revision `d70bba95` checks issue eligibility and requests 1,800-second links. An empty issue map suggests no new issue-specific grants under that code. Deployed source equivalence, prior capabilities, browser issuance, old consent, and outstanding liabilities remain unknown. The issuer limits attempts and cannot bound bytes sent directly to Dropbox. Do not suspend or reconfigure it.

Interpreting 2 GB as decimal leaves approximately 1,907 MiB free at inspection, about 605 MiB above the modeled 1,302 MiB pilot requirement. Additional reserves, unrelated growth, and beta exposure remain outstanding. This snapshot cannot satisfy the 60-second admission check.

## Ingress decision

[ADR-023](../../decisions/ADR-023.md) selects a temporary, publicly reachable `workers.dev` URL with bearer authorization. The owner accepts that rejected requests can consume Free-plan quota. No Zero Trust configuration, certificate installation, or DNS work is required.

### Alternatives considered

1. A [service binding](https://developers.cloudflare.com/workers/runtime-apis/bindings/service-bindings/) can connect an authorized caller Worker to a route-free target. A binding alone gives the Mac no invocation path. E1 found no existing caller in the target account. A new caller needs its own private entry point and would exceed the current one-Worker envelope.
2. [Remote bindings](https://developers.cloudflare.com/workers/local-development/bindings-per-env/) support service bindings. Static review of Wrangler 4.171.1 in the local issuer toolchain traced the remote proxy to preview session creation and an edge-preview upload. The fallback can register an account subdomain. This violates the present resource and preview constraints. Do not start a remote session. No such session was tested.
3. [Cloudflare Access](https://developers.cloudflare.com/cloudflare-one/access-controls/applications/http-apps/) on a public hostname still exposes an Internet-facing endpoint. A private application would need approved Gateway connectivity, a verified path to this Worker, a bounded cost and resource inventory, and independent operator access. No setup is approved. The existence of a private application feature does not demonstrate that the target can be reached this way.

These alternatives are outside the selected design. Verify the WsprryPi account subdomain before deployment. If it has not been registered, include registration and ownership explicitly in the ticket. Never register one implicitly or change an existing shared subdomain.

## Frozen local candidate

The following hashes identify the original revision. The linked source and builder now track the later continuation candidate.

| Input | SHA-256 |
|---|---|
| [Control module](../../../Services/Cloudflare/src/gate-e.mjs) | `c1db60f0e0315b546b933f1f81d23b25411d1925b5d30953fe51bf754c9ee62c` |
| [Configuration template](../../../Services/Cloudflare/gate-e.template.json) | `a59b1cc944f6648a13c3801a3650271c3a4051859450193e670597181a49f794` |
| Ordered input manifest | `b2c335d046b18af5946bb1723aede1ab76d3b78b93959aee5aecc8c7c5a7f7f5` |

The [builder](../../../Services/Cloudflare/tests/gate-e-build.mjs) hashes compact UTF-8 JSON containing ordered pairs of relative path and lowercase file digest for `src/gate-e.mjs` and the template copied as `wrangler.json`. It rejects drift. The manifest excludes test code, runtime tools, account selection, ingress, secrets, and the private ticket. Freeze and review any change separately. See [reproduction instructions](../../../Services/Cloudflare/README.md#gate-e-local-validation).

- Proposed name `wsprrypi-support-qualification`. One SQLite class, one namespace, one fixed coordinator name. Confirm no resource or migration collision. One temporary public Worker URL only. No custom routes, version URLs, triggers, assets, storage service, reporter API, or Dropbox access. The control module has no external fetch. No configuration switch enables uploads.
- The template omits activation values and defaults to denial. A later private ticket must bind the exact account, deployment version, and secret injection procedure. Supply `ACCOUNT_SUBDOMAIN` as the approved account label alone. Generate independent `PROBE_KEY` and `STOP_KEY` values from 32 cryptographically random bytes each per window, encoded as lowercase hexadecimal. Send only the appropriate token in `Authorization: Bearer <token>` over HTTPS. Never follow redirects. Keep the operator key out of the driver. Only the disposable local test harness holds both for scripted tests. Do not log control headers.
- Bind `CAMPAIGN_START_MS` to the first configuration across gates and `START_MS` and `END_MS` to the approved UTC window in epoch milliseconds. The end is exclusive, at most one hour after start and at most 28 days after first configuration. Confirm the original timestamp before approval. A December 15 start gives a January 12, 2027 outer deadline at the corresponding time. Schedule owner teardown before that instant.
- Only empty POST requests to `/probe` and `/stop` on the exact approved HTTPS origin are recognized. The Worker rejects invalid requests with an empty, non-cacheable 403 before object lookup. Local tests use a synthetic account label with networking denied. SQLite pins the campaign start and first accepted window and caps successful probes at three. A missing control row in an existing table blocks access. Preserve the original namespace and database throughout the campaign. A separate operator stop latches denial across restarts and remains repeatable after exhaustion. No reset route exists. Expiry ends access without a scheduled job. Neither mechanism deletes resources or prevents unsolicited traffic from consuming quota. Require an independent management-plane disable procedure even if the caller fails.

## Deployment preflight

On 16 December 2026 UTC the owner authorized Gate E, a separate WsprryPi-only Gate C refresh, and owner responsibility for teardown by 11 January 2027 UTC. Gate I still governs deletion. The refreshed dashboard showed Workers Free, zero daily requests and observability events, no projects or Durable Objects, zero SQL usage, and an existing account subdomain. No new subdomain is needed.

The first attempt stopped before provisioning. The active Wrangler session listed one account. Neither the WsprryPi name nor its dashboard account ID matched. Do not use the default account. No resources were created in that attempt.

On 16 December 2026 UTC the owner approved a temporary account token and 20 additional actions within the existing time, cost, and payload limits. The reviewed policy granted only Workers Scripts Write on WsprryPi. Cloudflare verified active status and expiry at 01:14 UTC that day. The account subdomain lookup succeeded and the script list was empty. Verification used the credential only in memory. The one-time display was closed, Wrangler authentication was preserved, and no reusable secret was retained. Expiry was scheduled. Revocation was not tested.

Stopped before deployment with insufficient actions remaining for provisioning, probes, verification, and independent shutdown. No Worker, namespace, endpoint, Dropbox operation, or Gate F activity resulted. A revised ticket must cover fresh credential handling, the exact hostname, independent shutdown, approved redacted telemetry, remaining exposure checks, and a complete execution budget. The candidate and its manifest remain unchanged. The maintainer owns teardown of existing campaign resources by the agreed deadline.

## Evidence and hold points

These counts and proposed limits describe the initial rehearsal. See the [execution ticket](phase-7-5-e3.md) for subsequent amendments and results.

Local network-denied validation used Node 26.15.0, pinned workerd 1.20261203.1, and Wrangler 4.171.1. The dry run packaged the module byte for byte. Separate workerd stores verified shutdown with probes remaining and concurrent quota enforcement. All seven control tests passed within the 54-test Node suite, including early rejection of malformed, duplicate, or missing bearer credentials and incorrect hosts. Local tests covered invalid origins and paths, secret separation, empty bodies, campaign and window expiry, delayed replies, concurrent probes, operator stop after probe key removal, restart, and database failure. The offline intake regressions remain distinct from these controls.

For a future ticket use the [Gate E limits](phase-7-authorization.md#hard-operating-envelope). One 60-minute window, 5–15 expected operator actions, at most 30 including retries, 4 MiB total setup control payload, zero diagnostic traffic, zero Dropbox calls, and $0 maximum spend. Count management and proxy overhead before approval. Proposed control checks use one wrong-key denial, one successful probe, one operator stop, and one denied post-stop probe. Allow one additional expired-window denial only within the operator window by choosing a shorter access window. Reserve shutdown capacity. These are proposed checks, not measurements.

Keep persistent request logging disabled. Before E, establish an authorized, redacted observation path that attributes version, operation, result, CPU, wall time, object requests, duration, and SQL usage without exposing headers, identities, or bodies. Verify precision and sampling, separate Worker and object costs, and apply the [CPU margins](../../cloudflare-free-budget.md). A dashboard aggregate or local dry run cannot qualify performance. Any telemetry configuration change requires renewed review.

Hold for confirmation of the exact temporary hostname, independent route shutdown authority, current account permissions and headroom, beta and storage reconciliation, approved telemetry, resource inventory, exact traffic bounds, and a dated teardown owner. Stop on ambiguity, drift, cost, unexpected exposure, missing evidence, or insufficient budget. Disable access within approved authority, preserve charges, and report incomplete verification. Gate I controls removal. The [E3 execution ticket](phase-7-5-e3.md) stopped during staging with a disabled Worker and namespace. No F1 pilot or production change occurred.

## Revision 6 diagnostic candidate

The [diagnostic ticket](phase-7-5-e3.md#revision-6-diagnostics) supersedes the earlier module for this run only. The template is unchanged. Module SHA-256 `8895531c8a82b3da7932fb32c0e6446f6ce0cf8b74a2680648268ad5b60ea495`. Ordered manifest SHA-256 `3f2a958fdd2eb37d036003dbcdf8e180d45f7e771a38c19f8f71dbd528502d67`.

## Revision 8 empty input candidate

For the [revision 8 run](phase-7-5-e3.md#revision-8-framing), the module SHA-256 is `f32bd890416c8a57724f51830f6c1e832606644f39f8bd86d1a53c23c4cb9f1c`. The template remains unchanged. The ordered manifest is `bfb58e56df1c7f0d0faeeea916691cec15e0191621234ad74dc692218c66f7b9`.

## Revision 9 continuation

The [continuation ticket](phase-7-5-e3.md#revision-9-continuation) uses module SHA-256 `613c23e071e073385863856971fb1130675979314cb27839d814fb7f5d414a00` and the unchanged template. Ordered manifest SHA-256 `6029a015d3dc1f7b63e21ab55f359947d76f05735237b3a09e63a706709376d6`. The operator supplies LEDGER_START_MS from the verified earlier interval only for initialized recovery.

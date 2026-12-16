# Phase 7.5.E2 · WsprryPi deployment preparation

**Gate B only. Hold deployment.** The control candidate below passed offline tests. No account operation, remote binding session, or live invocation is authorized by this record. Keep the [Gate D write hold](phase-7-authorization.md#phase-745-isolation-assessment). The [intake adapter](option-a.md#phase-75-wsprrypi-only-rehearsal) remains a separate simulation.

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

1. A [service binding](https://developers.cloudflare.com/workers/runtime-apis/bindings/service-bindings/) can connect an authorized caller Worker to a route-free target. A binding alone gives the Mac no invocation path. E1 found no existing caller in the target account. A new caller needs its own private entry point and would exceed the current one-Worker envelope.
2. [Remote bindings](https://developers.cloudflare.com/workers/local-development/bindings-per-env/) support service bindings. Static review of Wrangler 4.171.1 in the local issuer toolchain traced the remote proxy to preview session creation and an edge-preview upload. The fallback can register an account subdomain. This violates the present resource and preview constraints. Do not start a remote session. No such session was tested.
3. [Cloudflare Access](https://developers.cloudflare.com/cloudflare-one/access-controls/applications/http-apps/) on a public hostname still exposes an Internet-facing endpoint. A private application would need approved Gateway connectivity, a verified path to this Worker, a bounded cost and resource inventory, and independent operator access. No setup is approved. The existence of a private application feature does not demonstrate that the target can be reached this way.

Keep the target route-free. Before requesting deployment, identify a supported private caller and independently usable shutdown path, including their reachability, identity, lifetime, implicit resources, request limits, and teardown. If that requires expanding the envelope, obtain a revised decision first. No public or token-only fallback.

## Frozen local candidate

| Input | SHA-256 |
|---|---|
| [Control module](../Services/Cloudflare/src/gate-e.mjs) | `ba6acb99626c830c770d0ec776eb9eacfaac0a45a2046b0866b35e68d841204e` |
| [Configuration template](../Services/Cloudflare/gate-e.template.json) | `7b9a87e7d77b9215a9520b4082a3917e0c849c2f8da83ca4040233f01039505a` |
| Ordered input manifest | `a8a519419a9fc405bc00bc41cf57504d7e3a8fe66947407a5ff547e9210a19b9` |

The [builder](../Services/Cloudflare/tests/gate-e-build.mjs) hashes compact UTF-8 JSON containing ordered pairs of relative path and lowercase file digest for `src/gate-e.mjs` and the template copied as `wrangler.json`. It rejects drift. The manifest excludes test code, runtime tools, account selection, ingress, secrets, and the private ticket. Freeze and review any change separately. See [reproduction instructions](../Services/Cloudflare/README.md#gate-e-local-validation).

- Proposed name `wsprrypi-support-qualification`. One SQLite class, one namespace, one fixed coordinator name. Confirm no resource or migration collision. No public routes, version URLs, triggers, assets, storage service, reporter API, or Dropbox access. The control module has no external fetch. No configuration switch enables uploads.
- The template omits activation values and defaults to denial. A later private ticket must bind the exact account, deployment version, and secret injection procedure. Separate test-only 256-bit probe and operator keys use hex encoding. Keep the operator key out of the driver. Only the disposable local test harness holds both for scripted tests. Do not log control headers.
- Bind `CAMPAIGN_START_MS` to the first configuration across gates and `START_MS` and `END_MS` to the approved UTC window in epoch milliseconds. The end is exclusive, at most one hour after start and at most 28 days after first configuration. Confirm the original timestamp before approval. A December 15 start gives a January 12, 2027 outer deadline at the corresponding time. Schedule owner teardown before that instant.
- Only empty POST probes and stops on a synthetic internal origin are recognized. SQLite pins the campaign start and first accepted window and caps successful probes at three. A missing control row in an existing table blocks access. Preserve the original namespace and database throughout the campaign. A separate operator stop latches denial across restarts and remains repeatable after exhaustion. No reset route exists. Expiry ends access without a scheduled job. Neither mechanism deletes resources or prevents unsolicited traffic from consuming quota. Require an independent management-plane disable procedure even if the caller fails.

## Evidence and hold points

Local network-denied validation used Node 26.15.0, pinned workerd 1.20261203.1, and Wrangler 4.171.1. The dry run packaged the module byte for byte. Separate workerd stores verified shutdown with probes remaining and concurrent quota enforcement. All six control tests passed within the 53-test Node suite. Local tests covered invalid origins and paths, secret separation, empty bodies, campaign and window expiry, delayed replies, concurrent probes, operator stop after probe key removal, restart, and database failure. The offline intake regressions remain distinct from these controls.

For a future ticket use the [Gate E limits](phase-7-authorization.md#hard-operating-envelope). One 60-minute window, 5–15 expected operator actions, at most 30 including retries, 4 MiB total setup control payload, zero diagnostic traffic, zero Dropbox calls, and $0 maximum spend. Count management and proxy overhead before approval. Proposed control checks use one wrong-key denial, one successful probe, one operator stop, and one denied post-stop probe. Allow one additional expired-window denial only within the operator window by choosing a shorter access window. Reserve shutdown capacity. These are proposed checks, not measurements.

Keep persistent request logging disabled. Before E, establish an authorized, redacted observation path that attributes version, operation, result, CPU, wall time, object requests, duration, and SQL usage without exposing headers, identities, or bodies. Verify precision and sampling, separate Worker and object costs, and apply the [CPU margins](cloudflare-free-budget.md). A dashboard aggregate or local dry run cannot qualify performance. Any telemetry configuration change requires renewed review.

Hold for private ingress, shutdown authority, current account permissions and headroom, beta and storage reconciliation, approved telemetry, resource inventory, exact traffic bounds, and a dated teardown owner. Stop on ambiguity, drift, cost, unexpected exposure, missing evidence, or insufficient budget. Disable access within approved authority, preserve charges, and report incomplete verification. Gate I controls removal. No E3 ticket, Gate E deployment, F1 pilot, or production change has been executed.

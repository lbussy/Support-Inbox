# WsprryPi intake qualification · Q810 revision 2

**Revision 2 approved and stopped at C on 20 December 2026 after 94 seconds. No E or F activity. The [revision 3 amendment](phase-8-1-10-qualification-r3.md) governs the fresh run.** Revision 1 stopped at C on 20 December 2026 after 66 seconds. There was no verified collection path for paired invocation CPU measurements. E and F never began. No approval, elapsed time, quota evidence or credentials carry forward.

## Coordinated decision

> Approve Q810 revision 2 for one fresh C, E and F window with two isolated Workers, private invocation logging, temporary WsprryPi account Workers Observability Read access, encrypted synthetic fixture state and the limits below. Start only on my explicit restart instruction. Stop on any failed prerequisite. No production activation.

This is the historical decision. [Revision 1](phase-8-1-10-qualification.md) supplies the pinned sources, operator and owner roles, provider allowlist, issue selection, F cases, thresholds, exclusions, stop rules and closure requirements. This revision replaces its authority, timing origin, one-Worker architecture, in-memory PIN handling, telemetry callback, action budgets and predeployment telemetry prerequisite. [Section 21](../../implementation-plan.md#21-external-execution-authorization-gates) applies. No Gate I or J, production changes, Dropbox access, GitHub writes, uploads, account upgrades or paid overages. Incremental spend must stay at $0.

Approval expires unused after seven days. Record a new UTC start privately only on explicit restart. C ends by T+60 minutes, E by T+120, F by T+210 and closure by T+240. No extension, polling retries, fallback data source or second run. Keep the independent owner stop available throughout.

## C · Verify before mutation

Repeat the read-only baseline and twice-remaining headroom checks from revision 1, including logs, both Worker invocations per accepted control, object requests and storage. Confirm the dedicated subdomain, no name collisions, Free entitlement, log retention and access controls, no export or tracing, owner shutdown rights and version verification. Refuse if managed RPC logs may capture original request data, the source cannot support both execution models, or the read scope, clock synchronization within one second, precision or reserves cannot be established. No query of existing logs. Freeze the account, hostname, artifacts, exact deployment settings, selected issues, approved credential channel and limits privately. Actual field delivery on a new script is tested by the first E canary.

## E · Private telemetry canary

Stage both disabled. Only [si-q810-r2](../../../Development/CloudflareQualification/q810-r2/front.json) may receive a temporary workers.dev URL on the existing account subdomain. Keep observability off there. Give it HOST, START, PHASE, DRIVER, STOP and one CORE service binding. [si-q810-r2-core](../../../Development/CloudflareQualification/q810-r2/config.json) has no route, preview or public endpoint. Bind only one fresh SQLite SCREEN namespace and instance, START, PHASE, OPEN, CLOSED, PR, ADMIN, READER, KEY and SEAL. Use six distinct fresh 256-bit secrets, rotate DRIVER for F, preserve the original start and durable counters. Verify both versions, scope and bindings before enabling each phase. Use the same reviewed module bytes throughout.

[Ingress](../../../Development/CloudflareQualification/q810-r2/ingress.mjs) authenticates before forwarding only a fixed operation, phase and start by RPC. No public Request, IP, headers, or bearer value crosses that interface. Enable unsampled invocation logs and fixed console markers only on the private service and object. Disable traces. Account-managed logs can remain until their verified retention expires. The operator must accept that residual metadata before restart. Keep the separate expiring read token local. Account read permission is broader than the script filter. No raw query response files or debug dumps.

Run the seven E controls once. Four rejected requests must cause no private invocation. The authenticated probe must produce paired evidence before normal stop, then measure stop and verify post-stop denial. That last denial can reach the stopped object. Independently disable the public URL and confirm denial. Check private invocation counts and metadata against expected controls. Missing or ambiguous evidence ends the campaign. No provider calls in E. Re-enable only after all E checks pass.

## F · Measure each operation

Use [operator](../../../Development/CloudflareQualification/q810-r2/operator.mjs) with private HOST, START in epoch milliseconds, PHASE, DRIVER, STOP, ACCOUNT, TOKEN and the verified private VERSION UUID. Use default transport and clock. Keep the owner shutdown path independent. Require first malformed denial evidence before any GitHub traffic. Execute the [fixed sequence](../../../Development/CloudflareQualification/q810-r2/plan.mjs) once with no parallel driver. Measure each action before advancing. Stop and disable immediately on unexpected activity, drift, failed checks or loss of evidence. Never wait for telemetry to initiate emergency shutdown.

The [collector](../../../Development/CloudflareQualification/q810-r2/telemetry.mjs) waits 65 seconds after each measured response, then makes one bounded POST to the [telemetry query API](https://developers.cloudflare.com/api/observability/telemetry/methods/query/) with the exact private script and cloudflare-workers dataset, operation interval padded by one second and limit eight. Allow ten seconds per read. Require a completed matching account run, four unique events, matching version and time, one fixed marker and one successful invocation joined by request ID per execution model. Reject sampling indications, truncation, extra events, unexpected request fields, missing timings or reused evidence. Preserve only sanitized results. [Workers Logs](https://developers.cloudflare.com/workers/observability/logs/workers-logs/) floors CPU and wall time to milliseconds. Add one millisecond to each CPU reading before applying the original maximum and percentile thresholds. A single 7 ms reading therefore fails the p95 screen. The [ingestion delay](https://developers.cloudflare.com/workers/observability/query-builder/) may exceed the allowance. Fail closed.

## Limits and closure

| Phase | Hard ceiling including checks |
| --- | --- |
| C | 30 read-only actions, 4 MiB |
| E | 40 actions including at most 10 probes and two telemetry reads, 4 MiB |
| F | 100 driver requests, 10 GitHub GETs, 26 telemetry reads, 12 MiB total |
| Closure | 30 actions, 4 MiB reserved |

Plan seven E probes and 26 F driver requests, five GitHub reads, 28 telemetry reads total with 32 KiB maximum decoded response each. Reserve for 29 private RPC pairs including E post-stop denial and 116 expected events. Stop on any excess or unplanned invocation. Include read traffic in the phase byte caps. Keep all original per-body, grant, link, active invitation and 1 MiB test state ceilings. Preserve emergency shutdown even at a ceiling.

Stop admissions, disable the URL independently, verify denial and absence of alternate routes, set both phases OFF, disable private logs, remove temporary bindings containing secrets and revoke campaign credentials. Verify production version and routes unchanged. Record residual service, namespace, retention and any uncertain cleanup privately. Leave both scripts disabled for separately approved removal. Report any unverifiable shutdown immediately.

## Offline evidence and adversarial review

Run `bash Development/CloudflareQualification/q810-r2/offline.sh` from the repository root. The [harness](../../../Development/CloudflareQualification/q810-r2/offline.sh) checks pinned input hashes and workerd, denies network access including loopback, builds both bundles twice and compares bytes. Compare the private SHA256SUMS inventory before any deployment.

| Artifact | SHA-256 |
| --- | --- |
| front.mjs | c4e112bf165afe6333aa9da95b168c85b3351cd83c74568b6ed7fabee43b0b92 |
| candidate.mjs | 07a8fe7e3572a541986aca6b5a669e066e66dc3ebf829353de047eb978884c68 |
| SHA256SUMS | ee49b4c56a5dc27f0cce87af2202ca726c81d6d97ad613902330970971048a39 |

- The original callback could accept fabricated summaries. [Synthetic API tests](../../../Development/CloudflareQualification/q810-r2/driver.test.mjs) exercised both phases, wrong account, dataset, version, request and layer, duplicate and stale events, missing E and stop evidence, leaked fields, sampling, partial results, timing margins, oversized replies, redirects, timeout, expiry and replay. Failures stopped progression. Repeated stop calls shared one attempt.
- Ingestion delays can evict the object. Synthetic PINs now survive reconstruction as AES-GCM ciphertext bound to start and slot under a separate temporary key. Stop clears the sealed table. [Local runtime tests](../../../Development/CloudflareQualification/q810-r2/test.mjs) recreated the object between F calls and corrupted a sealed value in a separate run. Tampering halted before redemption. Interrupted cleanup may leave ciphertext until removal.
- Local workerd exercised E over service and object RPC. F used local bindings with mocked outbound traffic. The complete sequence yielded five simulated GitHub reads, one issue grant, four PIN charges and ten simulated links. Including interrupted and tamper cases there were eleven mock reads and zero unexpected provider dispatches. Stop during a pending lookup prevented further issuance.
- Residual uncertainty remains around managed RPC metadata, sampling, event shape, request correlation, ingestion time and real CPU. The measured stateless layer is the private dispatcher. Public ingress CPU is excluded. The pinned handler runs inside the object and the race shares one invocation. This screen cannot qualify production Free-plan performance or real storage. Require a fresh decision for changes to the collection contract. No synthetic result can satisfy a live gate.

# Q810 revision 6 · Caller isolation and recovery

**Approved and closed on 20 December 2026 UTC. C passed, E stopped, F never started.** The owner authorized one window including verified reuse. The [revision 5 window](phase-8-1-10-qualification-r5.md) is closed. Nothing in this ticket authorizes production activation, additional resources, deletion, migration, or a reset of prior charges.

## Finding

Revision 5 stopped on the first private Worker caller check after the OFF ingress acquired its CORE binding. The verifier compared each service caller's `worker_id` with the ingress ID. Cloudflare specifies `id` and `name` for `references.workers[]`. The separate `references.durable_objects[]` structure uses `worker_id`, `worker_name`, `namespace_id`, and `namespace_name`. See [Get Worker](https://developers.cloudflare.com/api/workers/methods/get/).

The old check fails on a correctly formed service caller and passes an empty caller list. The [offline regression](../Services/Cloudflare/q810-r6/isolation.test.mjs) reproduces the field mismatch. The revision 5 response was discarded. The incident establishes a verifier defect without proving which caller was present. The visible forward binding alone cannot establish the full inbound caller set.

## Required verification

The [isolation verifier](../Services/Cloudflare/q810-r6/isolation.mjs) pins two distinct Worker identities from the approved account. The private core must have exactly one service caller whose ID and name both match the temporary ingress. The ingress accepts no service callers. Missing, duplicate, unknown, malformed, foreign, or alternate-field callers stop progression. Do not fall back to a name-only match or accept the production Worker.

Independently verify the forward CORE service binding, default entrypoint, and exact service target. Require the core's local SCREEN binding, class, and stable namespace ID. If Cloudflare reports a Durable Object self-reference, all four object fields must match. Reject other object users, unexpected reference categories, routes, custom domains, queues, dispatch outbounds, exports, and tail consumers. The public route stays disabled through recovery. Preview URLs remain disabled everywhere. Keep the previously approved privacy and telemetry controls.

## Proposed recovery within existing limits

Reuse only the two disabled scripts and the unused SQLite namespace from revision 5. This explicitly replaces the earlier empty-inventory creation step for this proposed window. It requires the owner's new authorization. The historical supervisor expected production alone, would attempt creation, and used stale timestamps. Do not run it. No additional Worker, namespace, object instance, migration, deletion, or replacement name is permitted.

1. In C, repeat all revision 5 read-only checks. Record the production version and routes privately. Require the exact production and temporary names, both temporary phases OFF, no secrets, logging disabled, no enabled URLs, alternate triggers, unexplained deployments, requests or namespace use. Verify that no earlier Q810 URL was enabled or object reached using the prior closeout and current evidence. Zero storage alone is insufficient. Stop if provenance or nonuse is uncertain.
2. Freeze the original creation and deployment time interval from private revision 5 evidence, including the previously bounded clock tolerance. Capture newest-first deployment version IDs or unique eight-hex dashboard prefixes independently for both scripts. Expect three core versions (OFF, E, OFF chronologically) and two ingress versions (OFF, OFF). Do not manufacture baseline IDs from the API responses being tested. Check the original source digest and offline inventories. Prepare a fresh mode 0700 private directory, newly selected issue states, new clock and credential labels. No carryover of any release marker, prior secret, permission ID assumption, or action allowance.
3. In E, repeat the [single-attempt issuance procedure](phase-8-1-10-qualification-r5.md) with the derived R6 grant helpers. Keep the same distinct account-only scopes and exact UTC checks. After both verified grants, use only the bounded management transport. Require the existing subdomain and an untruncated [Worker inventory](https://developers.cloudflare.com/api/workers/methods/list/) of exactly three scripts. Preserve the pagination envelope for verification. Read only the metadata needed to exclude production. Never fetch production source, settings, log events, or bindings.
4. Before any Worker change, compare both [deployment histories](https://developers.cloudflare.com/api/workers/deployments/methods/list/) with the frozen evidence. Check timestamps, single versions at 100%, and [version module bytes](https://developers.cloudflare.com/api/workers/versions/methods/get/) for all five prior temporary deployments against the original digests. Verify current OFF bindings, disabled controls and caller isolation. On failure leave both scripts untouched, reconcile and revoke credentials, and stop. No discovery by trial deployment.
5. After preflight, enable only the approved private logging configuration. Stage the same byte-verified modules with fresh E bindings and no migration. Check the complete pair again before enabling the ingress and immediately after. Recheck on disablement, before F, after rotation, and through closure. Run the inherited fixed E controls only. Require post-disable denial and accepted telemetry evidence before F. Preserve all driver, timing and failure semantics. Only a fully successful independent closure permits a clean report.

## Operator integration

Use [qualify](../Services/Cloudflare/q810-r6/supervisor.mjs) and the [recovery implementation](../Services/Cloudflare/q810-r6/lifecycle.mjs) in the private operator. They have no default network, account, timer or credential channel. Supply the account-pinned read, list, and narrow write adapters, the frozen time window and dashboard baseline, the exact payload builder, a sanitized recorder, and the existing private controls. Require externally enforced per-phase time and byte accounting on every adapter. Authorize only exact temporary ID paths, PATCH for configuration and POST for reviewed versions. Never allow collection creation, migration, or DELETE. Keep the production identifier outside the mutation allowlist.

The supervisor must supply authorization and readiness decisions, call the original measured driver once per phase with the verified core version, perform a bounded independent denial check, and review the resulting evidence. Supply fresh F driver material before F staging. The closure callback must synchronously switch to the independent shutdown reserve without throwing. Regardless of any error, retain the independent owner stop, credential revocation and dashboard reconciliation outside that callback. Treat any failure, closure failure list, or unresolved exposure as a hold. Do not use the synthetic adapters as live evidence.

Record only the stage, target role, bounded counts and fixed comparison codes such as `caller.count`, `caller.shape`, `caller.id`, or `caller.name`. Never retain raw responses or sensitive fields. On failure after mutation, disable ingress first, contain both targets independently, remove temporary secrets through verified OFF versions, verify logging and routes separately from caller matching, revoke both credentials, and confirm production unchanged. A caller error still fails isolation even if shutdown succeeds. Escalate uncertain containment immediately. Preserve the disabled pair and namespace for separately authorized Gate I disposition.

## Limits and accounting

All [revision 4 ceilings](phase-8-1-10-qualification-r4.md), [revision 3 privacy rules](phase-8-1-10-qualification-r3.md), [revision 2 telemetry and isolation](phase-8-1-10-qualification-r2.md), and [original functional and stop conditions](phase-8-1-10-qualification.md) remain in effect. The only resource change proposed is verified reuse of the existing unused pair and namespace. One window, seven-day unused approval expiry, no retries or extension, no cost, no real submissions, no Dropbox access, no Gates I or J.

| Phase | Administrative ceiling | Planned allocation | Byte cap | Deadline |
| --- | ---: | --- | ---: | ---: |
| C | 80 | 64 baseline plus up to 16 recovery checks | 4 MiB | T+60 min |
| E | 160 | 100 dashboard and handoff, 60 management | 4 MiB | T+120 min |
| F | 80 | 40 dashboard, 40 management | 12 MiB | T+210 min |
| Closure | 96 | 46 dashboard, 50 management reserved | 4 MiB | T+240 min |

The mock success path used 43 E management calls plus two token verifications and one subdomain check for 46 of 60, 28 of 40 F management calls, and 16 of 50 closure calls. Budget actual bytes separately before dispatch. Administrative headroom cannot buy probe requests. Preserve ten E probes and two telemetry reads as ceilings, 100 F driver requests, ten GitHub GETs and 26 F telemetry reads. Run only the fixed sequence. Retain the 29 private invocation pairs, 116 expected events, one issue grant, five PIN grants, five active PINs, twelve simulated links, 1 MiB logical test state, individual response bounds, and twice-remaining reserves. No additional prior-log queries, public probes or sampling retries.

## Offline evidence

Run `bash Services/Cloudflare/q810-r6/offline.sh` from the repository root. The [network-denied harness](../Services/Cloudflare/q810-r6/offline.sh) reproduces the unchanged Worker and grant inventories, substitutes only revision-specific charge labels in private grant copies, and uses the original Worker bytes with simulated management metadata. The revision 6 SHA256SUMS digest is `623aa70e5e217c18bf3b2d672f2f925a1d48a321e3ee85a4fe9e4d8ace02fe85`.

Adversarial cases covered wrong and duplicate identities, alternate schemas, service and object confusion, changed or missing history, substituted module bytes, disabled-state drift, namespace mismatch, unexpected callers before opening, failed driver or denial evidence, and partial closure. Invalid recovery performed zero mutations. Caller drift blocked opening and both synthetic targets returned to OFF. No F followed an E failure. At offline completion, live reuse, isolation, telemetry and performance were unverified.

## Qualification record · 20 December 2026 UTC

C began at 16:38:43 UTC. The offline inventory, public issue states, account reserves, owner controls, scope previews, private handoff rehearsal, production baseline and disabled resource history passed. Both temporary credentials verified on their first attempts. E verified the five original deployments and modules, namespace binding and exact caller isolation before mutation. Both staged versions and the enabled pair passed their checks.

The E driver started at 16:51:26 UTC. Closure began at 16:52:33 UTC. The elapsed time fits the first 65-second measurement wait. The supervisor retained only `E / driver / unverified`. No accepted measurement or specific failure reason survived. Neither a telemetry delivery failure nor a CPU threshold violation is established. No retry, additional query, post-disable denial result or F run occurred.

Closure independently disabled ingress and restored both verified OFF versions without reported errors. Dashboard checks confirmed disabled URLs and previews, no alternate routes, secrets removed, logging off, both credentials absent after revocation, and unchanged production routes and active version at 100%. Both scripts and the namespace remain. The namespace showed two requests and zero stored bytes. Its prior nonuse and the five-deployment baseline no longer apply. Private invocation metadata remains subject to seven-day retention. No production activation, real uploads or Dropbox operations occurred.

Conservative administrative charges were 64 in C, 134 in E (92 dashboard and 42 management), zero in F and 52 in closure (36 dashboard and 16 management). E and closure byte accounting including reserves was 1,085,007 and 302,606 bytes respectively. The idle F allocation was unused. Keep qualification on hold pending offline diagnosis, a revised state recovery plan and fresh authorization. Gates I and J remain separate.

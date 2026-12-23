# Q810 revision 19 · Submission authorization

**Closed by owner decision.** Gates C and E passed. Gate F is accepted with the [R19-only exception](#accepted-closeout). Authority is exhausted. Do not replay this run or reuse its state. The procedure below records the approved scope. R19 supersedes the [R18 procedure](phase-8-1-10-qualification-r18.md) wherever it differs. R18 stopped before any Worker change. The scripts grant was revoked, the inventory was clean, and production was unchanged.

## Accepted closeout

The December 21, 2026 UTC run began at 12:55:49. Gate C verified the pinned build, dedicated owner session, inventory, reserves, Screen binding, and production baseline. Gate E verified the existing isolated Workers, namespace, and stopped object. The authenticated probe and stop returned 200. The independent denial returned 404.

Gate F completed all nine operations and authenticated stop. The live issuer exercised real public GitHub reads and simulated Dropbox responses.

| Path | Observed result |
| --- | --- |
| #477 | One concurrent winner (200), competing request and later repeat denied (429) |
| Follow-up PIN | Created (201), redeemed (200), replay denied (403) |
| Direct PIN | Created (201) and redeemed (200) without an issue |
| Ineligible requests | Closed #493 and pull request #489 denied (403) |

**Exception limited to this run.** After the acknowledged F stop (200), the independent request returned 403 at 12:59:10 UTC. The verifier required 404, 410, or 530 and recorded failure at denial. A 403 establishes refusal of that request alone. It does not prove route removal. The owner accepted the combined functional and containment evidence below, closing F without a rerun. Preserve the original failure and verifier unchanged. Future runs do not inherit a 403 exception.

- Automated closure completed at 12:59:22 UTC with no recorded cleanup failures. It checked OFF modules and bindings, secret removal, disabled logging, and isolation. Independent dashboard inspection confirmed core a512d294 and ingress 31ab6319 each OFF at 100%, both public and preview URLs disabled, and no custom routes.
- The sole Scripts grant was revoked and the reloaded inventory confirmed absence. Production remained on 912b77bb at 100% with unchanged routes. No activation. Dashboard actions were 8/15/0/12 for C/E/F/closure and management calls were 30/28/16 for E/F/closure.
- No actual Dropbox upload, download, or decryption occurred. The [synthetic delivery request](phase-8-1-10-delivery.md) is separate and unapproved. Disabled qualification resources remain in place. No Gate I or J authority follows.

## Acceptance

Gate F uses the actual issuer logic with public GitHub reads and simulated Dropbox links. Record each checked functional result immediately. Keep partial results after a stop. A pass requires all three workflows, ineligible issue denials, and verified closure.

| Workflow | Required outcome |
| --- | --- |
| Open issue | Two simultaneous requests for #477 yield one matching bundle and receipt pair and one denial. A later repeat is denied. |
| Follow-up PIN | After the issue allowance is spent, issue and redeem one PIN. Verify the pair, case, artifact, and consumption. Deny replay. |
| Direct PIN | Issue and redeem another PIN without a GitHub issue. Verify its own pair, case, artifact, and consumption. |

Reject closed issue #493 and pull request #489 without granting links. The nine operations are race, repeat, create1, followup, replay, create2, private, closed, and pr. Finish with authenticated stop. Each link must match its grant and file path. No real uploads, Dropbox calls, delivery confirmation, or later local issue correlation. This qualifies authorization only.

## Execution boundaries (historical)

- **C** — Use one fresh private directory, frozen UTC start in epoch milliseconds, and one browserWindow ledger. Keep the [owner and inventory checks](phase-8-1-10-qualification-r12.md#gate-c-dashboard-procedure-after-the-account-navigation-stop), synthetic masked rehearsal, shutdown access, production allocation and three routes, free capacity, and original Screen namespace, binding, Q810-r2 instance, and zero errors over a covering range. Omit clock exchange, duplicate public fixture reads, telemetry dashboard checks, and exact dashboard request or storage totals. Use local deadlines and API-verified grant validity. No external clock tolerance test.
- **Scope** — Use the R19 generated gate.mjs fields with account, start, reservesVerified, ordered reserveDays, host, issues, priorClosure and priorClosedStop true, screen (namespace, worker, instance, covering, errors), and production (name, active, active100, routes). Use the [R16 closure record](phase-8-1-10-qualification-r17.md#r16-evidence-and-stopping-point) and the R18 closeout. Stop if later activity invalidates the baseline.
- **E** — Use only one account-scoped Workers Scripts Write grant named `Q810R19-<start-ms>-S`. Apply the [direct masked transfer](phase-8-1-10-qualification-r18.md#december-21-run-and-revised-handoff) once with R19 prompts and no second role. Review the exact policy, empty conditions, account, and UTC validity. Verify active status, ID, and dates through the API. No Observability grant, token-list refresh during transfer, or reissue.
- **Isolation** — Retain the complete ten-row maximum inventory, original qualification pair, pre-run OFF versions at 100% (core 2920a9e4, ingress b2e9f220), pinned module digests, namespace, bindings, exclusive caller, and route controls. Keep logging, exports, and previews off. Only temporary qualification ingress may open. Verify each staged deployment before exposure. The first authenticated probe requires the isolated schema, empty sealed table, R16 start and both stop markers, no superseding start or intervening R17/R18 state, fresh R19 counters, and at most 1 MiB. Ignore historical usage totals. Never reset or migrate state.
- **Progression** — Keep seven E controls including role and phase denials, probe, stop, and post-stop rejection. For each phase release its E-clear or F-clear marker only after reviewing staging. Require functional results, stop, disabled ingress, and independent denial before E-accept or F-accept. Use fresh F driver authority. No CPU queries, console markers, telemetry acceptance, or 65-second collection waits. Retain bounded deployment propagation and route settling.
- **Closure** — Stop on safety failure, ambiguous writes, missing evidence, or exhausted limits. Never replay or reconstruct authority. Recover presentation failures only within the same ledger. Use HALT to interrupt work. Preserve the independent shutdown reserve. After exposure require denial, both OFF versions, disabled routes and logging, removed secrets, and independent dashboard containment if automated closure is uncertain. Revoke the single grant even on partial issuance, verify absence after reload, and compare production with the frozen baseline. Report any uncertainty. No production writes, activation, Gate I, or Gate J.

## Limits

Retain [phase and individual ceilings](phase-8-1-10-qualification-r12.md#limits-and-authorization-boundary) and [rollover reserves](phase-8-1-10-qualification-r11.md#utc-rollover-procedure). Seven-day unused authority expiry, four hours total, deadlines 60/120/210/240 minutes, actions 80/160/80/96, traffic 4/4/12/4 MiB, management 60/40/50 and dashboard 100/40/46 for E/F/closure. Keep twice-remaining capacity, production headroom, and zero incremental spend. No transfers, retries, or extensions. At most ten E probes, 100 F requests, five GitHub reads in F only, one issue grant, two synthetic PINs, six simulated links, and 1 MiB logical state. Zero telemetry reads. Retain only accepted nonsensitive metadata and IP for up to seven days. Never log credentials, PINs, or diagnostic content.

## Offline reproduction

Run `bash Development/CloudflareQualification/q810-r19/offline.sh` from the checkout. The [builder](../../../Development/CloudflareQualification/q810-r19/offline.sh) uses the pinned R18 offline build as source. It also accepts its verified offline directory as an argument. Check SHA256SUMS and every entry. Use only manifest-listed files and SHA256SUMS in a fresh 0700 directory outside Git. Never execute from a mock or previous run directory.

| File | SHA-256 |
| --- | --- |
| SHA256SUMS | `6a3dd133b818ca6d2c85c493577d7ae2ce832927c37f81ac05d025d0a09047e1` |
| candidate.mjs | `6caf68b862dd041c563c882fa3385b553ac1a5fbe0da15ba1c6edb1d40281d64` |
| front.mjs | `4634c2fb6b6dac438f5f2487c9d24a0e92c1a9e22cfd92e8076a8c2f9712324d` |
| manage19.mjs | `0a38be1675f2b4809be391c56197f9af187bfc3025175e0409cb215628c4404a` |

Follow [private input verification](phase-8-1-10-qualification-r12.md#offline-evidence-and-preparation). Copy only groups.json and Q810Input.app from verified inputs. Generate the supervisor with `python3 adapter.py /private/tmp/Q810-r12-source.Wrx0QU0N/manage11.mjs 6a3dd133b818ca6d2c85c493577d7ae2ce832927c37f81ac05d025d0a09047e1`. Verify its digest and run `node manage19.mjs` without arguments offline. The live-r19 invocation is spent. Never reuse its start file, markers, credentials, or object state.

The offline simulation used 30/28/16 management calls for E/F/closure. See the accepted closeout for live evidence. CPU headroom and actual Dropbox delivery were outside this run.

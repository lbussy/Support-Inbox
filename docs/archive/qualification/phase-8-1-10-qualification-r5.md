# Q810 revision 5 · Account credential issuance

**Approved and executed 20 December 2026 UTC. C passed. Both credentials verified. E stopped during disabled staging. F did not start. Closure verified independently. This window is spent.** The [revision 4 window](phase-8-1-10-qualification-r4.md) is closed. Its successful Gate C checks cannot be reused.

## Revision 4 incident assessment

The single revision 4 management token submission returned “An unexpected error occurred” in the dashboard. No one-time value reached the supervisor. Refresh showed only the pre-existing expired token. The supervisor made zero management requests. The empty input stop was local containment after the dashboard error. Neither Worker deployment, the telemetry collector, nor token verification had started. No provider error code, request identifier, or detailed rejection reason was recorded. Those facts do not distinguish request validation, a session problem, or a service failure.

The operator appended the campaign label to a generated name and then changed the expected name to match. The 39-character result fits the documented 120-character maximum. The successful [earlier qualification](phase-7-5-e3.md) also used account-owned Scripts Write credentials with scheduled expiry. Revision 4 reviewed one permission by label but checked only the number of permission IDs in the final JSON. Its start field was already in the past at submission. Cloudflare defines validity bounds and permits custom expiry. The evidence does not establish that naming, timing, or a specific permission caused the error. See [account-owned tokens](https://developers.cloudflare.com/fundamentals/api/get-started/account-owned-tokens/) and the [creation schema](https://developers.cloudflare.com/api/accounts/tokens/methods/create/).

**Disposition.** The local naming, permission comparison, timing, and repeat-submission controls are corrected. Cloudflare acceptance was unverified at preparation and subsequently confirmed in this run. No broader token, alternative account, global key, or exploratory issuance is authorized.

## Scope and limits

Only the issuance procedure changes. Inherit [revision 4 accounting and limits](phase-8-1-10-qualification-r4.md), [revision 3 privacy](phase-8-1-10-qualification-r3.md), [revision 2 isolation and telemetry](phase-8-1-10-qualification-r2.md), and [revision 1 cases and shutdown](phase-8-1-10-qualification.md). Keep the two existing temporary script names and pinned bytes. One WsprryPi account, zero incremental spend, no production changes, no Dropbox access, no Gates I or J. Only the owner's test IP and nonsensitive metadata are within the privacy exception. No credentials, PINs, diagnostic content, raw responses, or token screenshots in evidence.

| Phase | Administrative plan / ceiling | Programmatic bytes | Deadline from T |
| --- | ---: | ---: | ---: |
| C | 64 / 80 | 4 MiB | 60 min |
| E | 124 / 160 | 4 MiB | 120 min |
| F | 40 / 80 | 12 MiB | 210 min |
| Closure | 48 / 96 reserved | 4 MiB reserved | 240 min |

The plan includes 20 additional C interactions for two unsubmitted scope inspections and 32 additional E interactions for form replacement, verification, and contingencies within existing ceilings. Charge all dashboard interactions and API requests before dispatch. Verification uses one account token verification request per credential within E. No new probe, lookup, telemetry, grant, link, storage, or retry allowance. E retains ten probes and two telemetry reads as ceilings. F retains 100 driver requests, ten GitHub GETs, and 26 telemetry reads. Run the fixed sequence only. Keep the original closure reserve independent. Stop on the first failed prerequisite.

## Gate C · Read-only preparation

1. Repeat the full baseline and private manifest. Use a new private mode 0700 directory outside Git and sync storage. Do not reuse revision 4's hard-coded supervisor dates, issue selection, marker files, credentials, or approvals. Confirm the entire four-hour run fits before the UTC daily reset. Record T in epoch milliseconds only after explicit start.
2. Confirm a current owner-managed WsprryPi session, the active administrator role, independent shutdown, and an available authentication path. Resolve any sign-in challenge through the owner before issuance. Never collect a password or second factor in the operator. Confirm absence of either new campaign name and unresolved earlier campaign credentials.
3. Inspect two unsubmitted account-policy forms separately. From an empty custom policy select exactly Workers Scripts Edit for the management role and Workers Observability Read for the other. Check the human-readable summary against the selected permission and WsprryPi account. Pin the corresponding distinct 32-hex group IDs privately from each JSON review. Cancel both forms. Never derive expected IDs from the final submission itself. No token creation in C and no existing log queries.
4. Verify the local secure handoff using synthetic input and the frozen [offline sequence](../../../Development/CloudflareQualification/q810-r5/sequence.mjs). Bind the private supervisor to these checks before E. No activation if either credential cannot be privately received, verified, or revoked.

## Gate E · Single attempt per role

Use [prepareAccess](../../../Development/CloudflareQualification/q810-r5/sequence.mjs) with the frozen account, scripts and observability group IDs, and start. Keep dashboard calls in the supervised owner session and credential values in the private receiving process. The adapter contract below is mandatory. The module itself has no live transport.

1. For each role in order, use a fresh custom form. Select all and replace the generated name with the exact planned label. Use the same expected name throughout. Select the account and one permission, no templates or additional grants. Set the validity start to the next whole UTC minute plus three minutes from form preparation. Expiry is the rounded-down campaign start plus 239 minutes. Both fall within the original window. Verify the actual UTC timestamps in JSON regardless of dashboard timezone. This prospective start avoids ambiguity about past dates. It does not diagnose the old error.
2. The review adapter returns the independently observed account, name, absence check and permission label with the exact JSON review in memory. [The guard](../../../Development/CloudflareQualification/q810-r5/issuance.mjs) requires exact target, grant, scope, name, condition and window. Use [reserveOnce](../../../Development/CloudflareQualification/q810-r5/reservation.mjs) in the original private run directory to charge the name before submission. Record the charge even if the action becomes uncertain. Never click after the reviewed form changes or the planned start passes.
3. Submit once. The adapter must return immediately on a visible error or challenge. Wait only for completion of that same submission, bounded by the existing action deadline. Accept one unambiguous success and exactly one private handoff. No clipboard, shell arguments, debugging traces, or chat. Never dump the creation page. Keep the management and observation values separate. A missing value, ambiguous outcome, or transfer error stops both roles.
4. Wait locally until the scheduled start plus one second. Use the [account token verification endpoint](https://developers.cloudflare.com/api/accounts/tokens/methods/verify/) once per role. Require a successful response, distinct token IDs, active status and matching start and expiry. Pass only verification metadata to the guard. No polling or retries. Require both successful checks, distinct private values, and sufficient E time before staging. Never stage after a failed or partial pair. Continue the inherited disabled deployment, canary and shutdown sequence only after release.

## Failure and reconciliation

Record the phase, role, UTC time, action count, and safe classification such as validation, owner challenge, generic error, timeout, transfer failure, or verification failure. If the dashboard displays a numeric error code or support reference, retain only that identifier privately. Never inspect hidden traffic, save the full response, or query production logs. An explicit error is terminal even if a value appears later.

On any uncertain submission, stop new work. Reconcile all attempted names, including the current one, against the refreshed account inventory. Revoke only verified campaign credentials and independently confirm absence. If ownership or revocation remains uncertain, notify the owner immediately. On process loss use the charged names from the original directory for reconciliation only. No restart, resubmission, changed grant, additional token, or deletion of a charge marker. Compare production metadata and inventory as in revision 4. If an error repeats without detail, preserve the sanitized facts for owner escalation. No support message is authorized.

## Offline evidence and outstanding checks

From the repository root run `bash Development/CloudflareQualification/q810-r5/offline.sh` and `bash Development/CloudflareQualification/q810-r2/offline.sh`. Both use network denial. The separate revision 5 inventory SHA-256 is `1682be05c4638b3e3a5b7e6e50af6ffc3344949e5616dc49a6f6e3d5fe97ae9c`. The Worker and collector inventory reproduced revision 3 exactly at `de7e89fd4fc8f4c8d7c1066cc396fe5dd072aa9bc0614a789a2f538f435c8182`.

The guard rejected the old concatenated label, wrong single permission, expanded account scope, duplicate JSON keys, stale dates, clock rollback, early verification, duplicate token identity and replay. Twelve paired scenarios covered both grants, an ambiguous first or second write, private transfer failure, lost response, invalid status, changed expiry, exhausted time and pre-existing charge. A separate process confirmed that an exclusive charge survives process replacement. The original runtime, telemetry, tamper and stop tests passed with eleven mocked lookups across cases and zero unexpected provider dispatches.

These results cover synthetic adapters. The execution record below distinguishes the live result from the rehearsal.

## Execution and closure · 20 December 2026 UTC

**C passed.** Both frozen inventories reproduced. The clock, issue states, headroom, account, role, export controls, seven-day retention, shutdown access, private handoff, and production baseline checked out. Separate cancelled review forms established the two permission identifiers.

**E stopped before public access.** Each scoped credential was issued once, transferred privately, and verified active with the planned validity bounds and distinct identity. This establishes successful issuance without establishing the cause of revision 4's failure. Both temporary Workers passed initial OFF deployment, byte comparison, binding checks, and route checks. After the core transitioned to E, the verifier could not match a Workers reference's worker_id to the temporary ingress ID. The unexpected reference shape or identity remains unresolved. No raw response was retained. The ingress never advanced to E. No public URL was enabled, and no probes or telemetry queries ran.

**Closure.** The supervisor redeployed both OFF and verified the disabled bundles and bindings without campaign secrets. The core's final automated check did not complete after the caller mismatch. Independent dashboard checks confirmed both phases OFF, both public and preview URL switches off for each script, no custom domains or routes, and logging and tracing off on the core. The visible ingress service binding targeted the expected core. That observation does not establish the complete caller set. Both campaign credentials were revoked and verified absent. The production deployment matched the baseline at 100% traffic with unchanged routes. No production or Dropbox operations were performed beyond permitted production metadata review.

Conservative administrative charges were 50 in C, 119 in E including 21 management requests, zero in F, and 46 in closure including 14 management requests. No automatic retry. The two disabled scripts and isolated SQLite namespace remain for separate Gate I disposition. The namespace showed zero bytes. No production activation or further qualification is authorized.

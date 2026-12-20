# Controlled self-service for WsprryPi

**Proposed Phase 8.1 follow-up · Gate A documentation only.** Support Inbox would accept a private problem report and issue a single-use PIN without maintainer intervention. No public form, verification email, self-service PIN, or new permission exists today. Keep all issue allowances closed. The [controlled beta](phase-8-1.md#option-b-verification) and [maintainer invitation procedure](invitations.md) remain in force.

## One report per submission

Use the same private workflow whether or not the reporter has a GitHub issue. A maintainer should be able to identify the problem, reply to the reporter, and locate the corresponding files without opening the archive.

| Information | Proposed requirement | Meaning |
|---|---|---|
| Name or callsign | Required | Self-reported display name |
| Reply email | Required and verified before PIN issuance | Confirms mailbox access only |
| Problem description | Required, nonblank | What happened, including any relevant error |
| Expected behavior and reproduction steps | Optional | Context for investigation |
| WsprryPi GitHub issue | Optional | Reference to an existing issue in the project, without proof of authorship |

Bound input lengths, reject blank required values, and treat all text as untrusted plain text. Accept only a positive issue number or a canonical WsprryPi issue URL. Resolve it against the fixed project, exclude pull requests, and distinguish an unavailable lookup from an invalid reference. Let the reporter explicitly continue without a reference. Never post to GitHub or enable an issue allowance from the form.

Explain who receives the report, why contact information is needed, and how long it will be kept before collecting it. Warn against including secrets or diagnostic files in free text. Keep contact details and the complaint in a private Support Inbox record, separate from Dropbox filenames, receipts, archives, public issues, logs, and analytics. The report itself is outside the archive’s encryption boundary. Specify access controls, encryption at rest, retention, and deletion for unverified, expired, and completed reports before collecting real data.

## PIN issuance and case matching

1. Accept the report through a separate public Support Inbox endpoint after an abuse challenge and throttling. Assign an opaque report ID. Keep the existing administrative creation, status, and revocation credentials private.
2. Verify the reply address using a short-lived, single-use challenge bound to this report. Throttle sends and retries before contacting the mail provider. Avoid disclosing whether an address already has a report. Issue no PIN on failure.
3. After verification, issue one random six-digit code through the verified session. Preserve leading zeroes. Keep only a keyed verifier for the code and an internal reference from the report to the invitation. Prevent collisions and replay across both issuance channels. Do not log codes or verification links.
4. The operator uses the existing invitation flow in Maintenance or standalone SSH, reviews the diagnostics, and consents to delivery. The Worker atomically checks capacity, consumes the PIN, and binds the case ID, artifact ID, and server-generated filename stem before requesting the two Dropbox links. Refuse before consumption when admission is closed. After consumption, preserve the charge on uncertain outcomes.
5. The Mac reader checks the authenticated consumption record, stem, case ID, artifact ID, and null issue URL using the [existing checks](invitations.md). Join the report through the internal invitation reference. Display the reporter, verified reply address, complaint, optional issue reference, case ID, and delivery and inspection status together. Keep missing or conflicting associations for manual review. Never match by name, PIN digits, or arrival time alone.

The optional issue belongs to the report. The existing PIN path still produces a v1 receipt with a null issue URL. Keep the [Option B issue endpoint](implementation-plan.md#option-b) restricted to separately approved direct uploads. Preserve RC.2.4, both published clients, signed policy validation, redemption request and response shapes, encryption, manual inspection, and local export. No producer changes or new wire protocol are planned.

## Proposed operating limits

These are starting values for qualification. The [current ledger](../Services/Cloudflare/src/invitations.mjs) allows one active maintainer PIN and has no production daily or cumulative submission ceiling.

| Control | Proposed policy |
|---|---|
| Public PIN lifetime | 60 minutes, one use, never beyond signed policy expiry |
| Maintainer PIN | Preserve the existing single active 24-hour invitation and its revocation controls |
| Active public PINs | One per verified address and five project-wide, separate from the maintainer slot |
| Public code requests | Three per address per rolling 24 hours and five per network source per rolling hour, including retries |
| Failed redemption guesses | Preserve five per network source and ten project-wide per rolling 30 minutes across both PIN types |
| Outstanding grants | At most two unreconciled pairs across public, maintainer, and direct issue paths combined |
| Dropbox authorization | Two single-use links per grant, each valid for 30 minutes |
| Normal file limits | 25 MiB encrypted archive and 16 KiB receipt |
| Global daily submission count | No routine daily ceiling proposed. Stop issuance on exposure or monitoring failures |

Apply limits atomically across concurrent requests and restarts. Use keyed, time-limited identifiers for source and address counters. Protect the email channel separately against distributed abuse. Test shared networks, deliberate lockout, PIN-space exhaustion, and the increased chance of guessing any active code. Reserve no Dropbox links at form submission. If both grant slots are occupied, defer redemption without consuming the PIN. Reconcile a consumed grant before issuing a replacement.

## Storage exposure and shutdown

The [direct Worker](../Services/Cloudflare/src/direct.mjs) selects unique destinations and prohibits overwrites. The client writes directly to Dropbox. Either link can receive an oversized object, even the receipt link. The [Mac reader](../Packages/DropboxIntegration/Sources/DropboxIntegration/Discovery.swift) can refuse a download after storage has already been consumed. Shorter PIN lifetimes, verified email, and a limit on outstanding grants cannot enforce the number of bytes written.

| Outstanding grants | Maximum compliant data | Illustrative exposure at 150 MB per link | Illustrative exposure at 300 MB per link |
|---|---:|---:|---:|
| One | 25.015625 MiB | 300 MB | 600 MB |
| Two | 50.03125 MiB | 600 MB | 1,200 MB |

The [Dropbox API reference](https://dropbox.github.io/SwiftyDropbox/api-docs/latest/Classes/FilesRoutes.html) describes temporary upload links. A [historical Dropbox staff response](https://community.dropbox.com/en/discussion/333377/large-uploads-via-get-temporary-upload-link-are-terminated-with-413-request-entity-too-large) distinguished a 150 MB recommendation from a 300 MB rejection threshold. Neither figure is a verified current ceiling. The examples use decimal MB for the hypothetical link sizes and binary MiB for project limits. The provisional 200 MiB project allocation in the [bounded transport model](implementation-plan.md) is not reserved Dropbox capacity. One abusive grant could exceed it.

Track authorizations separately from stored bytes. Record issuance, expiry, expected paths, observed revisions and sizes, partial or rejected files, and confirmed removal. Count each stored object once, including oversized and unmatched files. Releasing a grant slot does not release retained bytes. Repeated completed submissions can accumulate indefinitely. Do not query Dropbox account space or request a quota grant.

Require authenticated monitoring of incoming metadata, including objects the reader rejects. Keep uncertain grants charged until both writes are reconciled or a fresh post-expiry review resolves missing objects and possible in-flight writes. A timeout, PIN revocation, or expired link alone cannot establish absence. Preserve local exports on failure. Never delete remote files automatically.

Suspend new grants on oversized writes, inconsistent accounting, storage refusal, breach of the approved retained-byte threshold, or stale monitoring. Fail closed if thresholds are unset. Block new public codes during suspension. Existing links may still be usable after shutdown. Continue read-only reconciliation, investigate the cause, and require a maintainer decision before resuming. Preserve the ability to return to restricted invitations with issue access closed.

## Decisions and qualification before opening

1. **Storage decision.** [Existing policy](implementation-plan.md) requires enforceable pre-storage bounds for unattended public intake. Public PIN generation is unattended admission. Demonstrate an independently enforced boundary or obtain an explicit owner-approved policy revision documenting residual exposure and recovery. Without either, keep public issuance disabled. A grant count or retrospective measurement cannot satisfy this requirement.
2. **Operating decisions.** Choose a retained-byte stop threshold, monitoring freshness limit, reconciliation procedure, mail delivery and challenge mechanisms, verification retry limits, and private report retention schedule. Review provider costs and privacy implications separately. No provider, expenditure, or policy exception is approved by this plan.
3. **Offline qualification.** With separate Gate B authorization, use synthetic reports and provider doubles. Test concurrent issuance, address verification, throttling, expiry, replay, partial writes, delayed metadata, oversized receipts and archives, restart, shutdown, and recovery. Verify that both frozen producer paths still match the existing contract, including reports with and without an issue. Check that mismatches cannot attach a bundle to another reporter and that maintainer invitations still work.
4. **Live qualification.** Follow [Section 21](implementation-plan.md#21-external-execution-authorization-gates) for separate external approvals. Demonstrate monitoring, bounded operating costs, controlled synthetic delivery, Mac inspection, reconciliation, and shutdown before requesting Gate J activation. Do not infer authorization from earlier beta tests.

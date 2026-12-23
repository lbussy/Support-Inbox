# Storage abuse prevention

An attacker can bypass the reporting client, fabricate metadata, replay requests, and abandon transfers. The maintainer may be offline for days. Local acceptance checks cannot prevent storage consumption. No public mechanism is qualified.

| Candidate | Finding | Disposition |
|---|---|---|
| Temporary Dropbox links | A link grant does not establish a byte ceiling. The mock accepted excess storage before rejection. | No unrestricted public fallback. The owner accepted storage exposure for both [WsprryPi issue and PIN grants](decisions/ADR-027.md). Qualification and activation remain separate. |
| Single-request controlled streaming | A permissive sink may keep a prefix. The B4 staged full-size screen exceeded the CPU budget. | Historical comparison only. |
| Bounded sequential sessions | Smaller invocations may reduce CPU pressure. Offset semantics, actual cost, and abandoned storage remain unresolved. | [Phase 7 local checks](archive/qualification/upload-qualification.md) passed. Provider and CPU evidence remain required. |

## Admission invariant

Subtract pending committed objects, active and uncertain reservations, remote quarantine, abandoned-session liability, and a safety reserve from configured capacity. Include receipts and avoid double counting transitions. Restrict grants further by actual provider headroom and unrelated use. Refuse when either balance is unknown. An expired authorization, cancellation, or successful local download cannot prove space was recovered.

[Option A](decisions/ADR-019.md) models 450 MiB outstanding plus 50 MiB unallocated, eight admissions per UTC day (four per project), two active submissions (one per project), one operation per submission, and three retries per unit. Reserve the declared size subject to project caps. Bound attempts separately, including failed requests. Keep per-project and global stops. Resolve the 30-minute authorization and 60-minute upload limits with bounded renewal before deployment. Model slow connections, offline backlog, shared accounts, and provider retention.

## Transfer controls to qualify

1. Bind independent operation capabilities to project, declaration, reservation, server-generated destination, and expiry. Keep tokens and session IDs private. Enforce issue-specific restrictions and bounded anonymous eligibility.
2. Investigate 128, 256, 512 KiB, and 1 MiB units. Before communicating with the provider, atomically fence the next operation and check remaining capacity. Enforce actual length and EOF independently of headers. Test timeouts, extra suffixes, cancellation, and provider hash options.
3. Use unnamed sessions until the complete reserved length is confirmed. On a lost append response freeze progress. Verify identity, offset, and byte consistency. Retry only a confirmed unapplied operation. Quarantine or abandon unresolved sessions while retaining liability.
4. Persist intent before finish. Reconcile lost commits at the exact reserved destination using identity, revision, length, and digest evidence. Never blindly append or overwrite. Verify the receipt and completion declaration independently.
5. Verify partial session charges, expiry, provider cleanup, and revision-safe deletion separately. A documented lifetime alone proves no space recovery. Require durable local disposition, explicit cleanup approval, and confirmed provider outcome before releasing the corresponding liability.

Preserve manual export and import if qualification fails. No silent transition to paid capacity or unrestricted links. See the [budget](cloudflare-free-budget.md), [recovery cases](archive/qualification/wsprrypi-qualification.md), and [decision register](decisions/README.md).

## Liability transitions

Use nonnegative integer bytes. For each physically distinct exposure, charge the maximum outstanding liability once. A new reservation includes both ciphertext and exact receipt bytes. Move its charge between active, uncertain, committed pending, quarantined, and abandoned buckets. A replacement session or destination with independent residual liability needs a separate debit. Never count a confirmation as an extra copy of the same object. Track request and attempt counters independently of byte releases.

Admission requires both configured capacity and fresh provider evidence. Subtract all liabilities and reserve from the configured allocation. From provider-reported free space subtract the reserve and any exposures not already reflected in that figure. Admit only up to the smaller remainder. If attribution is uncertain, conservatively charge the exposure again against provider availability or stop admissions. Never infer free space from the local database alone.

| Event | Required ledger outcome |
|---|---|
| Identical active authorization replay | Same identity and existing charge. No renewed grant or new destination. |
| Conflict or simultaneous operation | Reject or fence before side effects. Only the recorded owner may settle. |
| Response lost or lease expired during a write | Retain the full outstanding debit as uncertain. Prevent unrelated progress until reconciled. |
| Confirmed commit or quarantine | Transfer the charge to the corresponding bucket. Retain a separate unresolved charge for any missing counterpart or prior session still exposed. |
| Abandoned session or unconfirmed deletion | Preserve liability. Expiry of the application capability alone changes no byte balance. |
| Confirmed absence with no residual liability | Release exactly the reconciled charge once. Preserve replay protection through the applicable window. |

For example, 1,024 ciphertext bytes and a 512-byte receipt consume 1,536 bytes in an otherwise empty test allocation of the same size. A replay adds zero. After an ambiguous write, all 1,536 bytes remain unavailable even if the local copy is complete. The [offline doubles](../Tests/Contracts/README.md) model these bookkeeping rules in one process. Atomic provider behavior, true available space, reclamation timing, and cross-instance contention remain qualification questions.

# Storage abuse prevention

An attacker can bypass the reporting client, fabricate metadata, replay requests, and abandon transfers. The maintainer may be offline for days. Local acceptance checks cannot prevent storage consumption. No public mechanism is qualified.

| Candidate | Finding | Disposition |
|---|---|---|
| Temporary Dropbox links | A link grant does not establish a byte ceiling. The mock accepted excess storage before rejection. | No unrestricted public fallback. Invitations require explicit residual-risk acceptance. |
| Single-request controlled streaming | A permissive sink may keep a prefix. The B4 staged full-size screen exceeded the CPU budget. | Historical comparison only. |
| Bounded sequential sessions | Smaller invocations may reduce CPU pressure. Offset semantics, actual cost, and abandoned storage remain unresolved. | Preferred investigation under Phase 7, subject to separate external gates. |

## Admission invariant

Subtract pending committed objects, active and uncertain reservations, remote quarantine, abandoned-session liability, and a safety reserve from configured capacity. Include receipts and avoid double counting transitions. Restrict grants further by actual provider headroom and unrelated use. Refuse when either balance is unknown. An expired authorization, cancellation, or successful local download cannot prove space was recovered.

Provisional limits are 500 MiB outstanding, eight admissions per UTC day, six per project, two active submissions, one operation per submission, and three retries per unit. Reserve the declared size subject to project caps. Bound attempts separately, including failed requests. Keep per-project and global stops. Resolve the 30-minute authorization and 60-minute upload limits with bounded renewal before deployment. Model slow connections, offline backlog, shared accounts, and provider retention.

## Transfer controls to qualify

1. Bind independent operation capabilities to project, declaration, reservation, server-generated destination, and expiry. Keep tokens and session IDs private. Enforce issue-specific restrictions and bounded anonymous eligibility.
2. Investigate 128, 256, 512 KiB, and 1 MiB units. Before communicating with the provider, atomically fence the next operation and check remaining capacity. Enforce actual length and EOF independently of headers. Test timeouts, extra suffixes, cancellation, and provider hash options.
3. Use unnamed sessions until the complete reserved length is confirmed. On a lost append response freeze progress. Verify identity, offset, and byte consistency. Retry only a confirmed unapplied operation. Quarantine or abandon unresolved sessions while retaining liability.
4. Persist intent before finish. Reconcile lost commits at the exact reserved destination using identity, revision, length, and digest evidence. Never blindly append or overwrite. Verify the receipt and completion declaration independently.
5. Verify partial session charges, expiry, provider cleanup, and revision-safe deletion separately. A documented lifetime alone proves no space recovery. Require durable local disposition, explicit cleanup approval, and confirmed provider outcome before releasing the corresponding liability.

Preserve manual export and import if qualification fails. No silent transition to paid capacity or unrestricted links. See the [budget](cloudflare-free-budget.md), [recovery cases](wsprrypi-qualification.md), and [decision register](decisions/README.md).

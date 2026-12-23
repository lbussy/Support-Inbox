# Q810 revision 4 · Administrative budget

**Approved and started 20 December 2026 UTC. Gate C passed. Gate E stopped at credential issuance. Gate F did not start. This window is closed.** One fresh C, E and F campaign. This amendment changes only administrative action accounting and ceilings. [Revision 3](phase-8-1-10-qualification-r3.md) governs privacy and the local inventory, [revision 2](phase-8-1-10-qualification-r2.md) governs isolation, telemetry and test limits, and [revision 1](phase-8-1-10-qualification.md) supplies the inherited cases, pinned source, exclusions and closure rules. No authority carries forward from spent windows.

## Administrative ledger

Charge each dashboard navigation, focus change, field entry, selection, copy, confirmation and management API request before dispatch. Count an uncertain action as spent. Passive review of the same view and offline checks consume no external actions. Keep an independent tally for every phase. Unused capacity does not transfer. Headroom covers additional administrative controls and verification only. No automatic retries, additional test traffic, new credentials beyond the two approved scopes or expanded authority.

| Phase | Planned administrative actions | Plan | Ceiling | Spare |
| --- | --- | ---: | ---: | ---: |
| C | Account, usage and inventory 12, roles and scope inspection 12, production metadata and isolation 10, public issue selection and clock 4, retention and access controls 6 | 44 | 80 | 36 |
| E | Two scoped expiring credentials with private transfer 48, scope and target checks 8, disabled staging and namespace 10, version and binding checks 12, route controls 6, usage and evidence review 8 | 92 | 160 | 68 |
| F | Recheck isolation and headroom 8, rotate driver and stage both scripts 8, verify versions and route 8, monitor usage and respond to control events 16 | 40 | 80 | 40 |
| Closure | Independent containment and checks 12, remove secrets and disable logging 12, revoke and verify both credentials 16, production comparison and residual inventory 8 | 48 | 96 | 48 |

Reserve closure from the start. Stop before the next action exceeds any limit. Emergency containment always takes priority. C remains read-only. The management allowance cannot pay for any endpoint request or telemetry query.

## Unchanged limits

Keep C and E at 4 MiB each, F at 12 MiB and closure at 4 MiB reserved. Count programmatic control, driver, provider and telemetry bytes within the relevant phase. Account for dashboard interactions separately. E allows the fixed seven controls and independent denial verification within ten probes, with two telemetry reads. F retains 100 driver requests, ten GitHub GETs and 26 telemetry reads as ceilings. Execute only the fixed sequence. Preserve all per-response limits, 29 private invocation pairs, 116 expected events, five active PINs, one issue grant, five PIN grants, twelve simulated links and 1 MiB logical state. No extra sampling, polling or uncertain-write retries.

Same four-hour clock with C, E, F and closure deadlines at 60, 120, 210 and 240 minutes. Maintain twice-remaining reserves, independent owner shutdown and zero incremental spend. No logging credentials, PINs or diagnostic content. No existing log queries, Dropbox operations, real uploads, production changes, Gate I or Gate J. Stop on the first failed prerequisite and record disposition privately.

## Qualification record · 20 December 2026 UTC

**C passed.** Verified the pinned checkout, revision 3 inventory, unchanged Worker digests, synchronized clock, three public issue states, Free account reserves, seven-day retention, export settings, owner shutdown authority, scoped permission choices, and production baseline. The private input rehearsal matched a synthetic value without clipboard use. The management simulation exercised normal shutdown and containment on driver failure.

**E stopped.** The dashboard review showed a single account-scoped Workers Scripts Write permission and the intended UTC validity interval. Cloudflare displayed “An unexpected error occurred” on the sole creation submission. No credential value was observed. The dashboard supplied no specific cause. Treat the write as uncertain until reconciled. No resubmission occurred.

**Closure completed.** The refreshed account inventory showed only the original expired credential. No campaign token was present to revoke. The separate Observability Read credential was never requested. The supervisor was terminated with empty input. Its counters confirmed zero management API calls and no resources created. The only Worker remained the original deployment with matching active version and routes. No telemetry queries, endpoint probes, F actions, Dropbox requests, or production changes occurred.

Conservative administrative charges were 36 in C, 50 in E, zero in F, and 10 in closure. The action ceilings were sufficient for the work reached. The remaining deployment and screening steps are unqualified. Keep the campaign stopped pending fresh authority.

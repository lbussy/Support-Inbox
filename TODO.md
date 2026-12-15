# Support Inbox TODO

▧ Open · ⏳ In progress · ✅ Complete

| Phase | Status | Work |
|---:|:---:|---|
| 0 | ✅ | Repository initialization and source reconciliation |
| 1 | ✅ | Contracts, threat model, and synthetic test infrastructure |
| 2 | ✅ | Native macOS application foundation |
| 3 | ✅ | Local persistence and processing coordinator |
| 4 | ✅ | Cryptographic verification |
| 5 | ✅ | Archive inspection and project profiles |
| 6 | ✅ | Dropbox discovery and read-only intake |
| 7 | ⏳ | Cloudflare upload coordination and storage qualification |
| 8 | ▧ | WsprryPi producer integration |
| 9 | ▧ | QRSSMac producer integration |
| 10 | ▧ | Retention, cleanup, and maintenance |
| 11 | ▧ | Release qualification |

### Phase 7 progress

- ✅ 7.1 Local coordinator simulation
- ✅ 7.2 Read-only account discovery (Gate C)
- ✅ 7.3 [Offline experimental Worker and verification harness](docs/phase-7-worker.md) (Gate B)
- ⏳ 7.4 Isolated Dropbox configuration (Gate D)
  - ✅ 7.4.1 Inspect existing registrations
  - ⏳ 7.4.2 Retain WsprryPi Shared Support Intake. Enabling `files.content.read` and registering a verified callback remain pending.
  - ▧ 7.4.3–7.4.5 Approve the isolated test tree, verify separate grants, and assess remaining mixed-account access risks.
- ▧ 7.5 Isolated Cloudflare deployment (Gate E)
- ▧ 7.6 Feasibility pilot (Gate F1)
- ▧ 7.7 Extended qualification (Gate F2)
- ▧ 7.8 Authorized cleanup and verification (Gate I)
- ▧ 7.9 Final evidence review

### Option A — selected, implementation pending

- ▧ Record ADR-019 and update the [authorization plan](docs/phase-7-authorization.md) before external execution. Preserve the existing issuer. Split traffic and storage limits across deployments within the campaign caps, carrying F1 liabilities into F2.
- ▧ Use one coordinator codebase with separate Cloudflare accounts, Workers, credentials, and Durable Object ledgers for WsprryPi and QRSSMac. Recheck each account under Gate C, including WsprryPi APT usage and signing isolation.
- ▧ Confirm the provisional 500 MiB budget with 200 MiB for WsprryPi, 250 MiB for QRSSMac, and 50 MiB unallocated. Assign daily and concurrent limits within the combined caps. Check Dropbox headroom against concurrent grants across all partitions and the account free-space floor.
- ▧ Align the Worker, Mac, and fixtures on `/Support Bundle Intake/<project>/Incoming/`. Preserve WsprryPi files and isolate the proposed `/Support Bundle Intake/_Qualification/` tree.
- ▧ Rerun offline tests with independent ledgers before live qualification. Cover simultaneous reservations, full partitions, stale capacity, reallocation, rollback, project isolation, and aggregate reporting.

See [the selected architecture](docs/implementation-plan.md#5-system-architecture) and [reservation rules](docs/implementation-plan.md#66-storage-reservation-accounting). [Provider and Free-plan qualification](docs/upload-qualification.md) remain open. Public intake is disabled.

[Roadmap](ROADMAP.md) · [Implementation plan](docs/implementation-plan.md)

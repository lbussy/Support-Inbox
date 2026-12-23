# Phase 7.3 · Offline Worker qualification

**Historical single-ledger run, 15 December 2026. Gate B only.** See [Option A](option-a.md) for the current two-deployment harness. This is a local runtime result. No live upload is enabled. Read the [authorization plan](phase-7-authorization.md) before any future work. The [initial report](upload-qualification.md) describes the protocol, historical alternatives, and Node evidence.

## Gate C snapshot

The earlier authorized dashboard review found an existing support Worker in the selected account. The other account was excluded. No account identifiers, registration identifiers, domains, grants, or object names are needed to reproduce these planning figures. This snapshot was not refreshed during Gate B.

| Resource | Displayed allowance | Observed usage |
|---|---:|---:|
| Workers Free | $0, 100,000 requests/day, 10 ms CPU/request | 0 requests that day |
| Observability | 200,000 events/day | 0 events that day |
| Durable Objects | 100,000 requests/day, 13,000 GB-s/day | 0 requests and 0 GB-s that day |
| SQLite | 5,000,000 reads/day, 100,000 writes/day, 5 GB | 0 rows read or written that day, 16.38 kB stored |
| Dropbox Basic | 2 GB | 8.4 KB used |

Two development registrations were visible, one scoped and one explicitly marked App Folder. Their effective grants and shared visibility remain unknown. Do not presume either registration is reusable. Keep existing services and data in place. Access setup was still required for the proposed protected ingress. Event allowance alone does not prove per-invocation telemetry is available.

The proposed 208 MiB campaign ceiling is about 10.9% of 2 billion bytes. It appears to fit this snapshot. Recheck free space, unrelated consumption, residual liabilities, and the owner's reserve before any external write. No capacity is reserved. A later account move would require a fresh assessment.

## Build and trust boundaries

Run the [three offline commands](../../../Services/Cloudflare/README.md) on Apple silicon. The [build generator](../../../Services/Cloudflare/tests/build.mjs) embeds five source modules, selects compatibility date 2026-11-01, and binds a single SQLite Durable Object namespace to a private storage double. Node 26.15.0 and the pinned macOS arm64 workerd package 1.20261203.1 were used. The launcher checks the binary digest before execution. The canonical input digest is SHA-256 of the JSON array containing the compatibility setting followed by ordered module names and their byte digests as defined in the generator.

Worker source SHA-256 `af56c0f8baf04826c69e9d182ab8ddbbd6146641f4fe181c0c44e9448205e2d8`. This identifies the tested source and compatibility setting. Disposable test bindings, driver, fixtures, and ephemeral signatures are excluded. Rebuild and review any changed candidate before requesting deployment.

- [Worker](../../../Services/Cloudflare/src/worker.mjs) requires the offline mode, expiry, service bindings, POST, a known operation, and separate driver or operator access. The authority checks again inside the object. Only the operator may request records, reconciliation, or accounting. Synthetic driver proofs bind the source, nonce, expiration, and declaration. They do not qualify real edge eligibility.
- [Ledger](../../../Services/Cloudflare/src/ledger.mjs) uses synchronous transactions through either the Node adapter or Durable Object storage. One named authority handles both projects. Dispatch and settlement are separate transactions. No provider request runs inside either transaction.
- [Provider](../../../Services/Cloudflare/src/provider.mjs) accepts a private binding only. It models start, append, finish, receipt upload, and metadata lookup. Only generated arguments and bounded payloads reach the binding. There is no global network fallback, real Dropbox endpoint, or trusted audit journal. Unknown outcomes remain charged. The local double normalizes responses and cannot prove actual Dropbox behavior.
- [Driver](../../../Services/Cloudflare/tests/driver.mjs) holds disposable harness authority. The [verifier](../../../Services/Cloudflare/tests/verifier.mjs) gets only the GET-only read service, public key, expected binding, and fixture bytes. It authenticates the signed record and declaration before any read, then compares the returned path, object ID, revision, size, hash, and exact bytes. Test credentials expire after ten minutes. Only the private scratch configuration contains generated signing material.
- Test artifacts use synthetic age-prefixed bytes. The separate producer compatibility run uses real test encryption. No production key, application identity, project migration, or automatic decryption was exercised.

## Test manifest and outcome

| Suite | Cases | Result |
|---|---|---|
| workerd controls | Two 320 KiB pairs, invalid access and proof, unknown fields, oversize receipt, bad offsets, truncated and excess bytes, replay, renewal, cancellation, altered signature, wrong role, and read-only enforcement | Passed |
| workerd recovery | Concurrent first unit, lost response after named finish, repeated completion, three unsuccessful reconciliations | One advance, no record issued, full charge quarantined |
| workerd pilot rehearsal | 64 KiB canary, 25 MiB WsprryPi, 50 MiB QRSSMac at 256 KiB | Three exact readbacks, 1 + 100 + 200 units |
| Node regression | 29 coordinator checks and 24 size trials | 2,258 units and charges matched the [recorded series](upload-screen.csv) |
| Producer compatibility | Two WsprryPi v1 serializations and one proposed QRSSMac pair | All three matched. 121 differential receipt checks, 34 verification scenarios per project, and 57 archive rejections passed. |

The rehearsal uses 307 base driver calls plus seven operator calls, one Durable Object fetch per call. The double receives 301 unit writes, six finish or receipt writes, six settlement metadata requests, six record metadata requests, and six independent reads. These 325 calls exclude account polling, credentials, retries, and any real eligibility or audit service. The pilot has 75.0625 MiB of payload plus at most 48 KiB of receipts per direction. The test policy uses a synthetic 100 MiB free-space reading, 80 MiB capacity, and 1 MiB reserve. The scratch tree occupied about 147 MiB including the runtime. Local duration cannot establish CPU thresholds, durable duration, row charges, or cost.

## Assessment and remaining decisions

The first runtime check exposed missing SQLite support in the in-memory backend and a missing response length header. The launcher now provisions a temporary disk-backed namespace and the provider counts actual response bytes. A further review separated the read-only entry point, moved synthetic proof creation out of the coordinator, restricted generated bindings to private scratch, and brought receipt metadata observation inside the operation deadline. A stalled observation leaves the operation uncertain until trusted reconciliation. The pre-commit review reproduced a read before signature validation. Regression checks now require zero reads for an altered signature and rejection of a replaced object ID even when the bytes match. The Node journal can supply recovery proof. The Worker double deliberately cannot.

**Stop before Gate D.** Resolve test namespace and consent scopes with the owner. Before E, review ingress isolation, a real provider adapter, independent secret provisioning, telemetry, shutdown, measured headroom, and the new build digest. The offline policy, synthetic free-space reading, eligibility proof issuer, and provider double must never be used to authorize external storage. Rehearsal limits are driver inputs. External campaign counters, live availability checks, and verification of provider recovery semantics remain open. Apply the [Free-plan thresholds](../../cloudflare-free-budget.md) only to separately authorized measurements. No producer switch or public activation follows this result.

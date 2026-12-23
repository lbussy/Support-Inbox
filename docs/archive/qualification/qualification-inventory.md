# Qualification source and retention inventory

Start with [contracts and recovery](wsprrypi-qualification.md) and [measurements](qualification-evidence.md). This is a sanitized research record. Fingerprints establish file identity only. They cannot recover missing implementations.

## Recoverable committed sources

- WsprryPi, branch `codex/support-intake-qualification`, HEAD `69cc39dec7efee8e18c6ad6a4e6a35b23168ce43`. Review `AGENTS.md`, `support/dropbox-issuer/{README.md,worker.mjs,client.py,wrangler.jsonc,package-lock.json}`, `src/support_bundle_private_artifact.cpp`, and `scripts/maintainer/inspect_received_support_bundle.py`. The original worktree was locked at handoff. See the [current source review](../../existing-project-integration.md) for availability. The prompts and lab are outside this commit.
- QRSSMac, `main` at `4bc7945c639a60fa1594f12f703729173a7420d1`. See `docs/diagnostic-bundles.md`, `macos/QRSSMacSwiftApp/Sources/{DiagnosticBundleExport,DiagnosticManager,SupportBundleManifest}.swift`, and `tests/support_bundle_manifest_tests.swift`.

## Disposition of original dependencies

The [independent lab](../../../Development/Qualification/README.md) contains the retained code. Paths below are relative to the original support/dropbox-issuer/lab directory except WsprryPi: paths from the project root. Transferred paths are relative to Development/Qualification/lab unless indicated. Fingerprints identify the original bytes, including files subsequently adapted. Both runs were ignored. The candidate identity, Gate 2 report, and redacted log matched all three supplied fingerprints. All 17 original hash-list entries matched, including the synthetic manifest digest `439c35ec1e1fca3ead67428d2d3c2c30b5ea81b6e22d6f1312e4e510967a1a58`. Fresh randomized fixtures give different hashes.

| Original reference | Disposition | Destination or reason | Original SHA-256 |
|---|---|---|---|
| `WsprryPi:docs/development/support-intake-qualification-execution-prompt.md` | SUPERSEDED | Engineering handoff, qualification gates, and isolated launcher retain requirements and methodology. Old execution instructions and approvals are obsolete. | `f3c2256fbf0d7753fdeb3db302be377da2d245dcab7be324b515007f9cdec8ce` |
| `WsprryPi:docs/development/support-intake-qualification-prompt.md` | SUPERSEDED | Engineering handoff, qualification gates, and isolated launcher retain requirements and methodology. Old execution instructions and approvals are obsolete. | `eddf2bd48abd3a3cadf4c39e80c4e73116106bb57d10ff89e4f63f8daf279a37` |
| `.gitignore` | TRANSFERRED | Parent .gitignore excludes private local outputs. | `ab697b69270c7f8ab3a9653b333cf242de79c75482359a6b6e8de5a2ff1dfe24` |
| `ASSESSMENT.md` | SUPERSEDED | Engineering handoff and evidence retain variant tradeoffs, trust limits, migration cautions, and decision E. | `f39da236a1f0dcba70f729b4d08ebe178d3b4763b8b510b06d70d3571e054c99` |
| `BUDGET.md` | SUPERSEDED | Evidence records service limits, workload sensitivities, and thresholds. The historical authorization proposal expired. | `6c5b1cb7c446bee7893586b89477dd9841317b0c11fe8ff88016f9cba8e3d993` |
| `README.md` | SUPERSEDED | Independent run instructions and the engineering handoff replace worktree-bound commands and retain regression rationale. | `e0e2798c9f29baa99b57850c30ed8a6acfd94ca98982e7f9d225755993fa5814` |
| `RESULTS.md` | SUPERSEDED | Evidence and the per-attempt CSV replace duplicate result tables and local paths. | `04b54c6f8e31e26faeafa9880e54ccae02b04d0bd90346a6b8a29d0597d414a1` |
| `STATE.md` | SUPERSEDED | Engineering handoff records consent, authorization, uncertain commits, pairing, disposition, and recovery. | `33bbb85f286b2a46edfe3775546feca24552239bd2d0245115ea7a92dbd8fd58` |
| `bench.mjs` | TRANSFERRED | Same relative path, unchanged. | `bcc8ca8c54e11278429caf2d7a26dfa806c3ee2db63ee248ccef2eacf82d8774` |
| `fixtures.py` | TRANSFERRED | Private exported inspector path. | `4e23ea3f2d6b9b4348f6aec8d670782b7ca7dff6d954ce03081545382fb67fde` |
| `lab.test.mjs` | TRANSFERRED | Same relative path, unchanged. | `b460cf537f5f915572ae173b6debb767bbf1f997450691540ba23b663d299e82` |
| `local.mjs` | TRANSFERRED | Same relative path, unchanged. | `aa80fe3a4362f44c1ab41c26fc35457a9c9405897581892f204288b83b45e4a1` |
| `qualify.sh` | TRANSFERRED | Parent qualify.sh replaces checkout checks with isolated snapshots, pinned inputs, and offline execution. | `84ca0acb5488395c55a229c4bdbe44cd46fea16171479091c8bb80bbf6c3fb73` |
| `receipt-check/check.py` | TRANSFERRED | Private reference files, fixture boundary, and configurable OpenSSL root. | `505199388d423fef255c9697aa67d727c3a63081a573f904701b77ed89c9156f` |
| `receipt-check/writer.cpp` | TRANSFERRED | Same relative path, unchanged. | `9899a16bdc03d660496d047ec7379a442e2fa874697b63370048fca2c3975165` |
| `recovery.test.mjs` | TRANSFERRED | Same relative path, unchanged. | `85b2b891ac64520c391e60f74cd151319293241b5b4edd255629448a95fed6f1` |
| `runs/g2-screen-01/dry.mjs` | TRANSFERRED | screen/dry.mjs unchanged. | `c75d007b16130c729a75609f1cac10c39521e7be25fc93f1788ae0cbc3bd97fc` |
| `runs/g2-screen-01/live.mjs` | SUPERSEDED | Offline telemetry tests retain the decision logic and the evidence documents polling, gating, and teardown. Account access and deployment actions are deliberately omitted. | `0cd074774782b85827904a95ef405cdd7c8d8f89a5294a810715b08eb9f5b556` |
| `runs/g2-screen-01/redacted.log` | SUPERSEDED | screen/observations.json retains both telemetry windows. Evidence retains aggregate traffic and teardown without operational identifiers. | `c3a18e706cc337a5b8d5971db1f338870952888d1c48f56a46c52dc02524755e` |
| `runs/g2-screen-01/report.md` | SUPERSEDED | Qualification evidence retains the failed screen, attribution, measurement limits, and cleanup history. | `f080c29339f79bb4d3485373b537b09f372e5b4ae35325a55bbfe1963b19ec9f` |
| `runs/g2-screen-01/setup.mjs` | TRANSFERRED | screen/setup.mjs binds fresh fixtures and omits the deployment name. | `79fff05f5c42f2fd6265884ca16c0ee97f3712a55a44b429102aec32e3952bde` |
| `runs/g2-screen-01/sink.mjs` | TRANSFERRED | screen/sink.mjs unchanged. | `e6aea3efdc34ec8ff003fc9f52fab41bb55394cf25737e28671de6f595b02535` |
| `runs/q.FvtWLhHl/hashes` | SUPERSEDED | Individual source hashes and synthetic manifest digest are retained here. The absolute manifest path is obsolete. | `34db8b9cfc58b4d593a48342d4ef3dd1f5ccc51d7f50999f380e99817288543d` |
| `runs/q.FvtWLhHl/identity` | SUPERSEDED | Pinned revision, tool versions, and candidate digests are recorded here and in the evidence. Original includes a local path. | `3032c274a7c2e852e29ef340d95922e0b67e533c787393f66a8d0d9a2cf8982e` |
| `runs/q.FvtWLhHl/reassessment.log` | SUPERSEDED | The 62 regressions survive as executable suites. The historical result is in the evidence. Per-test durations are incidental. | `44d234eef92a5f67f10f7867b89f43b59941696ffae1c5707f553883fea00be1` |
| `runs/q.FvtWLhHl/results.jsonl` | SUPERSEDED | local-qualification.csv retains all 175 attempts without fixture fingerprints or request paths. | `72c08a57b4734ea44d6b8053c46198eb28a9048a90afa0be86929796d5084e61` |
| `runs/q.FvtWLhHl/summary.md` | SUPERSEDED | The evidence table was recomputed from the 175 observations. The summarizer recreates future tables. | `7056d37a3062ab5093b3bc02d3d5759e8348b5867686189777d7e1ff934583f4` |
| `stream.mjs` | TRANSFERRED | Same relative path, unchanged. | `d1fc15aeb68414764160cf3183c9b597c5035e49eca55b7c5d2f12b96d3a123f` |
| `summarize.py` | TRANSFERRED | Private run fixture paths. | `5a1b6ae348c7e3fd0c6b23e34ad344bb9af5f517a97def1c946994187fbb2865` |
| `transport.mjs` | TRANSFERRED | Same relative path, unchanged. | `c08962c83e3450449abf026431dab2ae4cc4a4941a384f3994469fdaa3fd744a` |
| `worker.mjs` | TRANSFERRED | Same relative path, unchanged. | `8ee6c17183155b2c461e73e94a69f96c20ec78daa6d655c7760df70d37cd0b17` |
| `workflow.mjs` | TRANSFERRED | Same relative path, unchanged. | `5d18549c2670c6dbb9d47914863a21120fcda326f49289a766831e97670e837d` |
| `workflow.test.mjs` | TRANSFERRED | Same relative path, unchanged. | `2a1533e37c86bf1de0928808157c9dd62d8db5fae82a4627620a47e7ba5545e8` |
| `wrangler.jsonc` | SUPERSEDED | Miniflare options in local.mjs and screen/dry.mjs specify the runtime and SQLite bindings. Public deployment configuration has no offline purpose. | `b9fe54b9b41cb0559873740ec4a9a76d8dbedc4929f7899bde5f5d0f4e118b1a` |

## Additional dependencies and exclusions

| Material | Disposition | Basis |
|---|---|---|
| Issuer worker.mjs | TRANSFERRED | A1 baseline, SHA-256 `67de49c6a20a649f81e3f1c47e05a7ea7060efe27859ce3789db44fd619884f8` |
| Issuer package-lock.json | TRANSFERRED | Exact lock, SHA-256 `13b8c1c8abac139ac86fba6f1d26f9040dd4cad98decf5031fd9f83765d3ff3e` |
| Issuer package.json | TRANSFERRED | Dependency versions preserved and unsupported direct test command blocked. Original SHA-256 `4ae7efefffb8a34bf4fa2d161ea0832f7399a15c881b676e9520b527e9079fb6` |
| WsprryPi LICENSE.md | TRANSFERRED | Full notice in LICENSE-WsprryPi.md |
| Five compatibility files listed in the lab guide | REPRODUCIBLY REFERENCED | Extracted as Git blobs from the pinned WsprryPi commit. Inspector SHA-256 `eaaeeb5124ada6839d632a1f85b29e2b257678979f16fa70bf693361452ed36e` |
| Other committed production and QRSSMac references above | REPRODUCIBLY REFERENCED | Pinned revisions retain the implementation and documentation. QRSSMac is outside this test suite. |
| Earlier scratch runs, local.jsonl, repeated test logs, and intermediate summaries | DISPOSABLE | Superseded by the identified final population, regression tests, and sanitized evidence. |
| Generated identities, fixtures, manifests, mock databases, and temporary capabilities | DISPOSABLE | Fresh isolated inputs and state are required. Historical randomized bytes grant no additional compatibility coverage. |
| Installed modules, caches, local settings, and deployment markers | DISPOSABLE | Rebuild from the lock and an independently populated trusted cache. No provider operation is retained. |

Disposable means unnecessary for this handoff. It grants no deletion authority. The subsequent provider requery and supplementary in-memory batch figures remain attributed observations. Their raw records were outside this reviewed set.

## Independence and retirement

There are no remaining experimental worktree dependencies for the retained investigation. A developer can compare producer bytes, exercise faults, repeat the local matrix, and check the failed historical CPU decision offline. Exact randomized input replay and reenactment of provider provisioning are outside this scope. The original notices, sanitized measurements, and executable controls preserve the useful engineering results. Secure a durable copy of the Support Inbox changes before considering retirement. Worktree removal requires separate authorization.

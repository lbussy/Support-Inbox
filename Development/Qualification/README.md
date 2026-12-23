# Offline support intake qualification

This is development-only research. The [historical evidence](../../docs/archive/qualification/qualification-evidence.md) describes the measured candidates. The [engineering handoff](../../docs/archive/qualification/wsprrypi-qualification.md) defines their limits. A passing local run establishes synthetic compatibility and regression coverage only. Public uploads remain unqualified.

## Run from the Support-Inbox repository root

Use an ordinary, trusted local clone of [WsprryPi](https://github.com/WsprryPi/WsprryPi) containing commit `69cc39dec7efee8e18c6ad6a4e6a35b23168ce43`. The working branch and any uncommitted source changes are irrelevant. Supply the checkout root, with AGENTS.md present, rather than a bare Git directory. The launcher reads five pinned blobs with lazy fetching and replacement objects disabled. It never checks out or executes changes in that clone.

```bash
bash Development/Qualification/qualify.sh ../WsprryPi
```

Use Apple silicon macOS with sandbox-exec, Bash, a Git supporting --no-lazy-fetch, Command Line Tools with C++20, OpenSSL 3, Python 3, Node, npm, age, and age-keygen on PATH. Set OPENSSL_ROOT if OpenSSL is outside the Apple silicon Homebrew openssl@3 prefix. The original lab used Node 26.15.0, Python 3.15.3, age 1.4.0, Miniflare 5.20261203.0-beta, and workerd 2026-12-03. Recheck compatibility on toolchain changes.

Supply a trusted npm cache populated for the included package-lock.json and target architecture. The default is the user's .npm directory. Set npm_config_cache to an absolute cache directory to override it. Provisioning dependencies on another machine is a separate prerequisite. In an approved dependency environment, an npm ci with lifecycle scripts, audit, and funding disabled against the two package files can populate a fresh cache. The launcher itself always uses offline installation, with no registry fallback. Never transplant an installed dependency tree or copy account settings.

## Isolation and operation

The supported entry point is qualify.sh. Direct execution of individual modules bypasses launcher safeguards. A missing tool, cache miss, missing pinned blob, or refused sandbox must stop the run. Do not remove the sandbox to make a run pass. The launcher copies an allowlist into a fresh mode-restricted temporary directory, prints its location, and starts a clean environment with private HOME and TMPDIR. It permits loopback and local sockets for Miniflare and denies other outbound connections. The mock dispatcher rejects unknown Worker requests. Use trusted local tools and services. No account, deployment configuration, live runner, real diagnostic input, or production identity is needed.

The sandbox denies reads of the reference checkout after blob export. To demonstrate independence with a separate tree still on disk, set EXCLUDED_TREE to its absolute physical directory instead. A readable AGENTS.md must become unreadable inside the sandbox before installation. Leave this override unset once that tree is gone. The script never requires the experimental worktree.

1. Install the locked dependencies privately, record tool versions and SHA-256 file identities, and generate fresh synthetic ciphertext and receipts. The offline production inspector checks each artifact. The disposable identity is removed in the generator's finally block. Treat interrupted runs as private.
2. Compile the pinned C++ serializer with the test driver and compare both receipt formats against the pinned SSH expression. The Python checker additionally guards the client source digest before evaluating the extracted expression.
3. Exercise the three regression suites including ledger restart, concurrency, failure injection, and workflow tests. Require at least the historical 62 passes and no skips. Inspect tests.log on failure.
4. Check the two historical telemetry windows offline, including the expected budget violation. Run the adapted private sink in Miniflare for 64 KiB and 25 MiB. The setup checks the original Worker and stream hashes and a fresh fixture manifest hash before transforming the source. A change to a pinned candidate requires a separate reviewed comparison identity. Never silently update a hash to force a pass.
5. Run 175 attempts covering A1, A2, and B1–B5. Recheck file hashes and validate ordering, byte accounting, hashes, object and session counts, call counts, and action status before accepting summary.md. Read results.jsonl for individual timings. A nonzero exit invalidates the run even if partial output exists.

Temporary runs include private synthetic inputs, derived ledger state, local dependencies, and test logs. Keep them outside version control. Retain only reviewed, sanitized findings after inspection. The launcher never cleans other runs. No local CPU or wall-time figure substitutes for provider telemetry.

## Layout and provenance

- The top-level worker.mjs is the pinned A1 issuer baseline. The adjacent package files retain the issuer dependency identity and lock. The npm test entry intentionally stops indirect execution.
- lab/worker.mjs and lab/stream.mjs contain the experimental candidates. lab/local.mjs provides the mock provider, eligibility checks, and local dispatch. lab/transport.mjs and lab/workflow.mjs model adverse transport and reporting conditions. Miniflare configures local SQLite Durable Objects directly. No deployable Wrangler configuration is supplied.
- lab/screen/ retains the synthetic same-deployment consumer and dry setup. observations.json contains only operation classes, timing, outcomes, status, and match flags. The offline checks require the recorded topology and exercise missing evidence and threshold failures. They cannot independently authenticate provider logs.
- The maintained WsprryPi reference supplies scripts/maintainer/inspect_received_support_bundle.py, support/dropbox-issuer/client.py, src/support_bundle_private_artifact.cpp, src/support_bundle_private_artifact.hpp, and src/json.hpp. The latter carries its own Niels Lohmann MIT notice in the pinned source. None of these files is vendored.

WsprryPi-derived files are preserved under the [upstream MIT notice](LICENSE-WsprryPi.md), copyright © 2024 Lee Bussy. Existing SPDX declarations are preserved. The notice applies to the upstream material and does not choose a license for Support Inbox. Dependencies retain their respective licenses. Consult the [disposition inventory](../../docs/archive/qualification/qualification-inventory.md) for original hashes, adaptations, and exclusions.

To compare a checkout with the validated executable snapshot, run `shasum -a 256 -c validated-source.sha256` from this directory. The manifest covers the transferred runtime inputs and launcher. Pinned reference files and random fixtures are separately hashed in each private run.

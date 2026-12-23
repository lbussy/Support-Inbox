# Phase 20 implementation prompt — Independent uploads

**Development complete.** This prompt records the original scope. For deployment, follow the [setup guide](../integrate-your-app.md). Independent live setup and Free-plan performance remain unverified.

The original assignment was to implement the [Phase 20 plan](phase-20-plan.md) in Support-Inbox. A developer starting with a clean checkout and their own accounts must be able to follow one guide, submit synthetic diagnostics from their app, and inspect them on the Mac without WsprryPi access or maintainer assistance.

Follow [repository instructions](../../AGENTS.md), the [execution prompt](implementation-prompt.md), and [Sections 7.2 and 21](../implementation-plan.md). Record the checkout, branch, commit, existing changes, and authorized gates. Preserve unrelated work. This file grants no authority. Use A for documentation and B for local implementation and network-denied synthetic tests when authorized.

## Implement one working example

1. Compare [Standard Report v1](../../Contracts/Standard/README.md) with the existing [Worker](../../Services/Cloudflare/src/worker.mjs), coordinator, ledger, and Dropbox adapter. Identify built-in assumptions and change only what the Standard path needs. Ship one example configuration with intake disabled. Bind one project, key ID, repository, App Folder destination, and finite budget on the server. Fail closed on inconsistent settings. Preserve built-in checks and behavior.
2. Reuse open-issue and single-use PIN admission with rate limits and separate shutoffs. Show how the maintainer issues a PIN, adding a command only if needed. Validate the bounded receipt before admission. Atomically spend the issue allowance or PIN and reserve both files against the project budget. Bind the transfer to the exact receipt and UUID. Count pending and uncertain writes.
3. Use the existing bounded session path, starting at 256 KiB per unit. Verify actual body length before each provider write. Enforce the lower of configured and contract limits on the receipt and ciphertext. Check the declared ZIP size at admission and leave decrypted ZIP verification to the Mac. Check ownership, expiry, offset, and remaining allowance. Keep provider credentials and session IDs private. Commit the exact ciphertext first and receipt last, without overwrite or autorename. Reconcile uncertain results before retrying. Stop and retain the reservation if unresolved. Never use the WsprryPi direct-link exception or check Dropbox account space.
4. Provide one runnable Python example that builds a synthetic ZIP, encrypts it with age, creates the matching receipt, and uploads the pair. Show where the caller supplies diagnostics. Keep local export available on failure. Explain interrupted transfers and fresh encryption with a new UUID after conflicts. Configure the reporter with the verified public recipient and key ID. Keep the private identity off the reporter and outside synced storage.

## Write the guide alongside the example

Create `docs/integrate-your-app.md` and link it from Getting Started and the Standard Report README. Follow the plan’s setup sequence. Separate maintainer and reporter steps. Include prerequisites, exact commands, safe placeholders, expected results, and the request and response examples needed to implement the same flow in another language.

- Cover the signed Mac build, key generation, Dropbox App Folder registration, Worker-only OAuth grant (`files.metadata.read` and `files.content.write`) and token refresh, mapping `/Reports` into desktop sync, project setup, key enrollment, and monitoring.
- Cover Cloudflare Free deployment, SQLite Durable Object binding and migration, secrets, GitHub issue access, PIN administration, and the disabled endpoint check before enabling test intake.
- Walk through the example with an open issue and a second submission from the developer’s app with a fresh PIN. Follow each UUID through sync, receipt matching, explicit decryption, and inspection. Include missing-pair diagnosis, shutdown, revocation, and rollback that preserves spent grants.

## Verify and report

Run every offline case in [the plan](phase-20-plan.md#3-prove-it-works), existing transport regressions, and the real Standard reader against the example. Use mock provider call records to prove rejected excess bytes never reach storage. Test failure with usable local export. Review the complete change adversarially against the plan, fix in-scope defects, rerun affected checks, and repeat until no actionable findings remain.

Obtain separate Section 21 approvals before account inspection (C), registration and grants (D), isolated deployment (E), bounded external synthetic runs (F), or remote cleanup (I). Complete independent local work while gated steps remain pending. With authorization, measure the Free deployment against Section 7.2, including maximum-size traffic. Have another developer follow only the guide on isolated infrastructure with synthetic data, including a failed upload and local recovery. Fix gaps and repeat from clean setup.

Report changed files, commands, redacted evidence, skipped or failed checks, and the exact stopping point. Keep live qualification open until offline checks, the independent walkthrough, and Free-plan qualification all pass. Leave other repositories, existing deployments, and their grants untouched. No SDK, new service, Mac UI, production activation, or release. Do not stage, commit, push, or publish without explicit authorization.

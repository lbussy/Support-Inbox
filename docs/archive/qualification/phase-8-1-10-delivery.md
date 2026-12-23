# WsprryPi synthetic delivery · Authorization request 1

**Approved 2026-12-21 UTC. Gates B, C, D and F closed successfully. See [delivery results](#delivery-results).** [R19](phase-8-1-10-qualification-r19.md#accepted-closeout) established authorization with simulated links. This is a separate request under [Section 21](../../implementation-plan.md#21-external-execution-authorization-gates). It does not reopen R19. The owner approved these scopes together subject to the dependencies below.

## Approved scope

| Gate | One-time scope |
| --- | --- |
| B | Prepare and validate the local qualification adapter and synthetic fixtures in Support Inbox. Use the frozen WsprryPi uploader read-only and the Support Inbox reader in a disposable profile. |
| C | Verify the intended WsprryPi Dropbox account, existing registration, callback, and qualification folder identity. Inspect only the configuration and exact test paths needed below. |
| D | Authorize two separate online PKCE grants on the existing WsprryPi Support Intake App Folder registration. No new app, folder, persistent credential, consent expansion, or production credential use. |
| F | Run one controlled delivery of three synthetic pairs, including one public GitHub issue lookup and independent verification of the six Dropbox objects. |

Require explicit start for external work after offline rehearsal passes. Approval expires unused after seven days. One four-hour window from external start, including closure. Stop new transfers by hour three. No retries, additional submissions, paid resources, or incremental spend. No Cloudflare access or deployment, producer changes, production activation, QRSSMac, release, or automatic remote deletion. Gates E, G, H, I, J, and K are excluded.

## What would be demonstrated

Generate three distinct, valid synthetic support archives, schema 1 receipts, and disposable age material outside Git and sync. Use the frozen RC.2.4 shared uploader through its console and standalone entry points with synthetic approval. No real diagnostics, device access, personal information, or RF transmission. Use a private local issuer and fresh SQLite ledger for all three paths. No public listener. Bind the registered OAuth callback to loopback only, validate state and PKCE, and close it immediately after use.

1. **Open issue.** Use the console path for WsprryPi/WsprryPi #477, verified open and not a pull request by one unauthenticated, uncached GitHub GET. Consume only the isolated allowance.
2. **Follow-up.** After that allowance is spent, create one local invitation and use the standalone path with its PIN. Associate this second pair with the issue locally.
3. **Direct contact.** Create a separate invitation and redeem it without an issue. Keep the case independent.

For each path, request two real temporary upload links, post the encrypted bundle and corresponding receipt, and read both back with the separate reader before advancing. Check the expected grant stem, unique sibling names and revisions, upload and readback content hashes, lengths, ordinary SHA-256, and exact bytes against the originals. Require Support Inbox to validate the receipt, decrypt and safely inspect the archive, and match the original synthetic contents. Verify the direct issue URL, null issue URL for both PIN receipts, and consumed invitation, case, and artifact bindings. Preserve the follow-up association locally. A successful POST alone is insufficient. Report each path separately, including any partial delivery.

This verifies the producer-to-Dropbox-to-reader path through a local issuer. It cannot establish deployed routing, production refresh credentials, full Pi UI behavior, or Free-plan performance.

## Isolation and exposure

- Use the maintainer's verified Dropbox account and [existing App Folder](phase-7-authorization.md#phase-744-app-folder-transition). Match the registered App Folder and local synced qualification path to the owner’s trusted configuration. Under the owner-approved restart amendment, verify the local synced qualification directory and require both roles to return the exact API path `/_Qualification/Incoming` with matching folder IDs. Stop if missing, ambiguous, or changed. No root listing, production `/Incoming` access, existing file reads, account-space checks, or quota scope.
- Writer scopes are `files.metadata.read` and `files.content.write`. Reader scopes are `files.metadata.read` and `files.content.read`. Require exact scopes, distinct short-lived tokens, matching account and registration, and no refresh token. Keep credentials, PINs, private keys, OAuth values, and capability URLs out of logs, chat, Git, persistent profiles, and command arguments. Keep reader and writer in separate local processes. Give the uploader only the two single-use links for its current pair.
- **Shared-folder risk.** Dropbox grants cover the entire App Folder. The writer can modify or delete production data, and the reader can access other submissions. The path boundary is enforced locally. Require an offline-reviewed outbound adapter that permits only the specified calls, exact folder and six fresh names, and add-only writes with strict conflict handling and no autorename. Block arbitrary paths, redirects, overwrites, deletes, and other destinations. Do not run the deployed beta or rely on the legacy qualification mode, which bypasses automatic issue and PIN admission. Exercise the current admission code locally, replacing only credential acquisition and destination selection. Verify those boundaries with network denied before requesting credentials. Record reviewed file hashes privately and stop on drift.
- Maximum intended storage is three ciphertexts of at most 1 MiB each plus three receipts of at most 16 KiB each, totaling 3,194,880 bytes. Six single-use links valid for up to 30 minutes. A leaked link can allow a larger write before expiry. The intended size is not a Dropbox-enforced limit. Preserve local validation and [ADR-027](../../decisions/ADR-027.md).
- Traffic ceiling outside interactive sign-in and consent is 31 requests. Allow one GitHub GET (512 KiB response maximum), two Dropbox OAuth exchanges, two folder metadata checks, six temporary-link requests, six upload POSTs, six exact-path metadata reads, six revision-bound downloads, and up to two test-token revocations. Allow at most 12 MiB combined application traffic including control data. Reserve remaining verification and closure costs before each pair. Use only the registered Dropbox authorization flow, official Dropbox API and content endpoints, returned validated Dropbox upload URLs, and the fixed public GitHub issue endpoint. No GitHub credentials or writes. Providers may observe IP, timing, synthetic filenames, and receipt metadata.

## Stop and cleanup

Stop immediately on identity, scope, isolation, privacy, budget, or integrity failure, unexpected traffic, ambiguous issuance or write, provider refusal, or owner stop. Block new issuance, preserve local exports and charges, and reconcile only already attempted names within the remaining read budget. Never replace a failed or uncertain pair. Treat unconsumed capabilities as outstanding through expiry. No cancellation of shared app consent or production sessions.

Close local services and revoke only the two temporary tokens where independently safe. If revocation could affect shared access, discard the local tokens, record their expiry, and report residual access until expiry. Preserve redacted evidence and private recovery material for uncertain writes. Otherwise discard disposable keys, plaintext, and transient credentials after verification. Report exact object count, observed bytes, per-path results, outstanding links, access disposition, and production isolation. Retain the synthetic remote files for a separate Gate I decision with the exact paths and revisions. No automatic deletion or permanent purge.

## Offline record and handoff

On 2026-12-21 UTC the [local harness](../../../Development/SyntheticDelivery/prepare.sh) rehearsed all three workflows with networking denied. The frozen console and standalone uploader paths, local admission ledger, encryption and Mac inspection ran against simulated GitHub and Dropbox responses. All six simulated objects matched on readback and all three archives passed inspection. The final rehearsal used 201,382 bytes of synthetic objects. The browser consent flow, live callback listener, issue status, folder identity and actual delivery remain unverified.

The review checked path restrictions, callback state, duplicate parameters and add-only writes. Folder mismatch, excess scope, closed issue, partial upload, incorrect hash, revision change, altered bytes and failure during the second pair each stopped the rehearsal. The writer validates each returned link before requesting another. The uploader transport override applies only to the frozen producer module.

- Keep the clock stopped until explicit start within seven days of approval. Use only the reviewed private build. Check the private offline review digest against SHA256SUMS and verify all files before execution. Stop on drift or missing evidence. Rebuilding does not renew authority.
- Count Gate C in the four hours. Confirm the existing registration, account, callback and local qualification path before either grant. The first attempt stopped before grants because the historical folder ID was discarded. The restart requires agreement between the two grants before issuance of any upload link.
- After C, use the staged [one-use entry point](../../../Development/SyntheticDelivery/start.py) in isolated Python with a clean environment and private stdin for the verified identifiers, original external start time, scope confirmation and reviewed digest. Firefox opens a private approval window automatically for each role. Approve Dropbox access only for the intended account. If launch fails, use the printed local address in a private window for that same attempt. A HALT file in the private pair workspace stops new transfers. Never replay an uncertain attempt.
- The harness reserves 29 requests and 9,486,336 application bytes. Leave the two optional revocations unused when shared consent could be affected. Discard temporary credentials and report expiry and any outstanding capabilities. Retain exact remote paths and revisions privately for a separate decision. No remote deletion.

## Writer stop and offline OAuth repair · 2026-12-21 UTC

The amended run stopped during writer authorization after a blank browser page. The original helper suppressed the cause. Issuance was unconfirmed, so the closeout conservatively accounted for possible writer access through 17:24 UTC. No reader grant, upload link, GitHub check or transfer followed. Do not replay the spent build.

The revised helper binds both loopback addresses before opening Firefox. Only a local address goes into browser arguments. The staged build compiles the application's [Swift callback parser](../../../Packages/DropboxIntegration/Tests/DropboxIntegrationTests/LoopbackCallback.swift) and its wire validator. The production reader requests offline access and supports persistent refresh tokens. The helper keeps separate online PKCE grants with exact role scopes and no Keychain access.

A browser confirmation means the individual grant passed token, account, lifetime and scope checks. Both folder checks must still agree before delivery. Idle connections and incidental browser requests do not consume the grant. A denial, bad callback or failed exchange stops the attempt. The browser receives a static explanation and the private record captures the role, stage and sanitized reason without callback contents.

Network-denied review covered both simulated browser flows, unrelated requests, duplicate headers and parameters, incorrect state, denial, exchange failure, redaction, folder disagreement and all three synthetic workflows. Launch, sockets and providers were simulated. Live Firefox behavior and Dropbox delivery remain unverified. No restart is authorized by this repair.

## Delivery results

On 2026-12-21 UTC the separately authorized restart passed C, D and F. Automatic Firefox presentation was unreliable. The owner completed both approvals using private browsing. The two temporary grants matched the expected account, exact role scopes and qualification folder identity. The public issue lookup passed for #477.

| Workflow | Files verified | Combined bytes |
| --- | ---: | ---: |
| Open issue | 2 | 67,157 |
| Follow-up PIN linked locally to #477 | 2 | 67,120 |
| Independent PIN | 2 | 67,111 |

All six single-use links were consumed. Six distinct revisions and 201,388 bytes reconciled with the attempted names and sizes. All three pairs passed exact readback, receipt validation, decryption and archive inspection. Private evidence retains paths and revisions. Local scratch was removed and temporary credentials discarded without revoking shared consent. Recorded writer and reader expiry times were 17:30:13 and 17:30:51 UTC respectively.

The six synthetic files remain in the qualification folder pending a separate Gate I decision. No production activation or remote deletion occurred. This result covers the local issuer with real Dropbox delivery. Deployed routing and production credential refresh remain outside the result.

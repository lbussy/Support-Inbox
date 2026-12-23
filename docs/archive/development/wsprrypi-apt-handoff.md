# WsprryPi handoff — APT distribution and diagnostic intake

Use this handoff in the WsprryPi APT session. Review the active Raspberry Pi OS APT plan, project instructions, and current work before editing. Within the authorized APT scope, reconcile the plan, architecture decisions, phase prompts, and TODO with the decisions below. Report conflicts and outstanding hosting decisions. Keep the existing phase sequence and station migration and recovery requirements.

## Cloudflare ownership

The 15 December 2026 read-only review found the active `wsprrypi.net` zone in the WsprryPi Cloudflare account on Workers Free. No DNS records, Worker routes, Workers or Pages projects, or Durable Objects were displayed there. The beta support issuer was still in the personal account. No zone transfer is needed. Recheck current settings and quotas before any separately authorized deployment.

## APT distribution

Plan for `apt.wsprrypi.net` as a stable HTTPS entry point. Cloudflare handles DNS, the hostname certificate, and redirects. GitHub hosts the release repository and package assets. Prefer native redirect rules so package downloads need no support Worker. GitHub Pages for structured indexes is an option. Confirm the repository and exact path mappings before enrollment. Keep the incremental recurring cost at $0 and account for any shared Cloudflare usage.

The WsprryPi release workflow owns signing, publishing, and rollback. Verify actual APT clients across Bookworm and Trixie, armhf and arm64, stable and opt-in prerelease channels. Test HTTPS redirect chains for signed metadata, indexes, and versioned packages, including signature and hash failures, cache consistency during publication, and retrieval from the prior snapshot. Preserve exact-version installation, existing station migration safeguards, and non-Pi installation, update, and recovery scripts.

## Dropbox and support boundaries

**Each project gets its own [Dropbox App Folder](../../decisions/ADR-022.md).** Replace earlier shared-root planning references in authorized WsprryPi work. Preserve historical directories. The [replacement registration](../qualification/phase-7-authorization.md#phase-744-app-folder-transition) passed temporary grant checks at the app root and qualification directory. QRSSMac provisioning is deferred.

| WsprryPi use | Dropbox display path | API path inside its App Folder |
|---|---|---|
| Intake (planned) | `/Apps/Support Bundle Intake/WsprryPi/Incoming/` | `/Incoming/` |
| Synthetic qualification (verified) | `/Apps/Support Bundle Intake/WsprryPi/_Qualification/Incoming/` | `/_Qualification/Incoming/` |

Never include the display prefix in API requests. Bind destinations to the verified project registration, account, namespace, and environment. Both live grants resolved the same qualification folder ID using metadata only. Payload testing and production setup require separate approvals.

Leave the legacy `/Support Bundle Intake/` tree, beta issuer settings, outstanding grants, and existing submissions untouched. Do not rename, copy, move, delete, or automatically import legacy material. Keep qualification out of normal discovery. The coordinator owns destination selection. Preserve the WsprryPi v1 receipt and keep remote paths out of reporter control.

The proposed allocations are 200 MiB for WsprryPi, 250 MiB for QRSSMac, and 50 MiB unallocated, with a separate 1 GiB free-space floor. The deferred share cannot be borrowed. Bound ongoing beta exposure before testing. Verify writer and reader separation independently. Dropbox has no role in APT distribution. Keep APT publication credentials and signing keys separate from support deployment, Dropbox grants, and decryption identities.

## Beta transition and limits of this handoff

Reserve `support.wsprrypi.net` in the design for the separate support Worker. Qualify WsprryPi first. The beta-only rollout permits a breaking transport change after qualification and separate approval. Update signed browser settings and regenerate pinned SSH packages and commands together. Preserve local export, existing encryption compatibility, consent, and anonymous and issue-specific reporting. Stop old issuance and reconcile outstanding work before switching writers. Activation and retirement require separate approvals.

APT planning may proceed independently. This handoff grants no authority to change DNS, access credentials, configure Dropbox, deploy, publish, contact testers, change the beta issuer, modify Support Inbox, or implement support integration. Treat Support Inbox as a read-only reference. The new WsprryPi App Folder is verified. Only the empty qualification subtree has been provisioned.

## Support Inbox references

- [Dropbox destination contract](../../../Contracts/Common/declaration.md#dropbox-destination-binding)
- [Project accounts and partitioned storage](../../decisions/ADR-019.md)
- [WsprryPi qualification and beta cutover](../../decisions/ADR-020.md)
- [APT hosting and redirects](../../decisions/ADR-021.md)
- [Phase 7 authorization plan](../qualification/phase-7-authorization.md)

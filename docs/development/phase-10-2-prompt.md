# Phase 10.2 implementation prompt — Documentation and getting started

When the owner selects Phase 10.2, update the engineering documentation and write a getting-started guide for someone deciding whether to adopt Support Inbox. Follow [repository instructions](../../AGENTS.md), the [execution prompt](implementation-prompt.md), and the [Phase 10.2 requirements](../implementation-plan.md#phase-102--documentation). This prompt grants no execution authority.

## Establish the baseline

Record the checkout, branch, commit, working changes, and release candidate being documented. Identify the applicable Section 21 gates. Use Gate A for documentation and confirm authorization for any local build or synthetic testing under Gate B. Preserve unrelated work. Compare claims against the current code, tests, and qualification records. Flag any behavior you cannot verify.

## Update the engineering references

1. Trace the documented architecture and submission contracts through intake, verification, inspection, retention, and recovery. Preserve [permanent archive containment](../decisions/ADR-028.md) in every example.
2. Check prerequisites, build commands, test instructions, deployment notes, and recovery procedures against the candidate. Identify which steps require separate authorization. Do not deploy or change live systems.
3. Keep one authoritative procedure for each task, link to it from other pages, and repair broken links. Label superseded procedures while preserving decisions and historical qualification evidence.

## Write the adopter guide

Link the guide prominently from the [README](../../README.md). Explain who the app serves, supported workflows, prerequisites, accounts, costs, and privacy responsibilities. Separate offline requirements from those for live intake.

Walk a new reader from a clean checkout through a synthetic offline evaluation. Give exact commands, a safe fixture source, expected results, troubleshooting, cleanup, and a help contact or support route. Show how to recognize a received packet and review it safely without opening raw archive members. Use no real submissions, credentials, or private identifiers.

Verify [Phase 10.1 onboarding](application-definitions-plan.md) with a synthetic project. Cover Dropbox parent selection and sharing boundaries, the one-time age prerequisite, application folder discovery, encrypted monitoring, decryption approval, manual fallback, optional Branding and Configuration subfolders, the local Projects folder, Reload Definitions, validation errors, rollback, and recovery.

Explain what changes for live WsprryPi intake, including access controls and current limitations. Distinguish the controlled beta from unrestricted public intake. Mark QRSSMac integration as post-release.

## Verify and report

From a clean checkout of the documented revision, follow the engineering build instructions and the adopter walkthrough independently. Use external build directories and synthetic data. Record commands, environment, expected and observed results, and any blocked or skipped steps. Correct documentation errors and repeat affected checks. Verify links and heading anchors, review public examples for private data, and check that planned features are clearly labeled.

Report changed files, verification evidence, unresolved discrepancies, and steps needing separate approval. Keep Phase 10.2 open if acceptance checks remain incomplete. Stop before Phase 11. Do not change application behavior, activate services, commit, push, or publish without separate authorization.

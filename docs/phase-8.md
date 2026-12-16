# Phase 8 — WsprryPi controlled beta

Gate G covers local producer integration under the [approved exception](decisions/ADR-020.md#phase-79-wsprrypi-decision). The [WsprryPi producer commit](https://github.com/WsprryPi/WsprryPi/commit/ea7a4212ac59422e2810902ac0e552f9dd45c2b5) merged into `devel` by fast-forward and is based on `fc350dc905d778e9cf136cf96cda929f648d39c5`. Its operator instructions live in `support/dropbox-issuer/README.md` and `docs/support-bundle-private-intake.md`. Keep the two repositories coordinated when reviewing this change.

## Delivery

This section records the original Phase 8 implementation. [ADR-025](decisions/ADR-025.md) selects the replacement HTTP LAN workflow for Phase 8.1. Intake remains closed.

The browser requires a signed active manifest opting into the exact issuer at `https://support.wsprrypi.net`, an existing issue, browser cryptography and timeout support, and explicit consent. The [issuer](../Services/Cloudflare/README.md) requires an enrolled HTTPS console origin. The SSH package uses a digest pin and a separate build option to select the issuer. Manual File Request reporting, including anonymous reporting, and local exports remain available.

Both clients use separate temporary links for the original age ciphertext and v1 receipt and check the returned Dropbox content hashes. Preserve local copies on uncertain delivery and reconcile before retrying. A transfer confirmation leaves acceptance to the maintainer.

## Local evidence

- WsprryPi passed signed manifest preparation, lifecycle, production manifest, simulated C++ validation, production adapter, HTTP route, collector, SSH client, and legacy issuer checks.
- Chrome exercised consent, duplicate actions, invalid links, policy changes, a two-block ciphertext, and receipt hash failure with simulated services. Desktop and mobile review covered transfer results and recovery guidance.
- The direct Worker passed the offline build and local runtime checks with synthetic provider responses, including origin checks and 64 KiB and 25 MiB cases. The compatibility harness exercised pinned reference revisions, including 121 receipt differentials. DropboxIntegration passed 23 tests each in debug and release.

## Remaining boundaries

No live browser CORS exchange, Pi hardware trial, production signature publication, or deployment occurred. Older strict clients may reject the optional signed field. Coordinate compatible versions, approved origins, issue allowances, and package verification before any cutover. Keep the existing beta issuer intact. Activation requires Gate J and retirement requires separate approval.

The [pilot](phase-7-6.md#live-execution) does not establish hostile-client storage bounds or Free CPU qualification. Public intake remains disabled. QRSSMac qualification remains open.

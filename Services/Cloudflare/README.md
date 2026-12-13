# Proposed Cloudflare coordinator

No service is deployed or configured by this directory. The proposed coordinator controls eligibility, abuse limits, atomic reservations, fenced operations, and authenticated completion records. It must keep provider tokens and session identifiers away from reporters. It never receives the maintainer's decryption key.

The [historical screen](../../docs/qualification-evidence.md) failed the CPU gate. The [offline lab](../../Development/Qualification/README.md) is unsuitable for deployment. Keep public submission disabled until the [storage requirements](../../docs/storage-abuse-prevention.md) and [Free budget](../../docs/cloudflare-free-budget.md) are demonstrated together.

Gate A authorizes documentation only. No deployment commands, account access, provider resources, credentials, or live tests belong here. The owner must separately authorize any isolated deployment, benchmark, cleanup, and production activation under Section 21 of the [plan](../../docs/implementation-plan.md).

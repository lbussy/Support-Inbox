# Contributing to Support Inbox

Consult the [roadmap](ROADMAP.md) and [repository instructions](AGENTS.md) before changing files. Keep each contribution within the agreed phase. Describe which behavior is proposed, implemented, measured, or unresolved. Identify assumptions and changes to project compatibility in the review notes.

## Working locally

- Keep build output and DerivedData outside the checkout. Record dependency provenance, retain reproducibility lockfiles, and preserve upstream notices. The [WsprryPi notice](Development/Qualification/LICENSE-WsprryPi.md) applies to derived material. The owner has not chosen a repository license.
- Use only generated [synthetic inputs](Tests/Fixtures/README.md). Document prerequisites, failure handling, and the exact checks run. Use the supported [isolated launcher](Development/Qualification/README.md) only for an authorized research task. Never substitute a live account for a mock.
- For UI changes use Impeccable and exercise keyboard navigation, non-color status cues, scaling, and both appearances. For contract changes identify both writers and readers and add positive and negative compatibility tests.
- Keep each Markdown prose paragraph on one source line. Use the Oxford comma. Retain tables, code blocks, and lists where appropriate.

## Review evidence

Follow the [testing guide](docs/testing.md). Check the actual file list, including ignored and untracked paths, inspect changes for sensitive data, and verify links and whitespace. Summarize the affected documentation or explain why no document needs updating. Preserve historical evidence separately from new results. Report limitations and any incomplete gates. Use [private disclosure](SECURITY.md) for sensitive findings.

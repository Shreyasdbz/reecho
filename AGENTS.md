# Instructions for coding agents

Read [`CONTRIBUTING.md`](CONTRIBUTING.md) and
[`docs/architecture/overview.md`](docs/architecture/overview.md) first. They are
binding.

- Build core-out in the order in `docs/product/feature-set.md`. Tier 1 development can proceed while two-Mac validation and signing are open; both are gates for the next public release.
- Keep `docs/` and the project board current in the same change that alters scope or design.
- Follow the [release checklist](docs/product/macos-distribution.md#release-checklist) for every macOS release.
- The app builds and tests only on macOS. On other platforms, limit work to docs, planning and platform-independent tooling.
- Never add a network call to the app without an ADR; the product is local-only.
- Do not state a performance or accuracy number that was not produced by this repo's eval suite; quote external numbers with their source.

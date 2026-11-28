# Contributing

## Where things go

- Project-level planning (research, architecture, decisions): `docs/`.
- Epics and tasks: the [project board](https://github.com/users/Shreyasdbz/projects/10). Open an issue before starting work that is not already tracked.
- A design decision that is hard to reverse gets an ADR in `docs/architecture/decisions/`.

## Issues

Keep them few and well scoped. Each issue states the outcome, the acceptance
criteria and what is out of scope. Epics list their child issues. Update status
on the board when work starts and when it lands.

## Code standards

- Logic goes in `packages/ReechoCore`; the app target holds views and wiring.
- Every source file starts with a short header comment stating its purpose. Public types and functions have documentation comments.
- No force unwraps or force casts outside tests.
- Format and lint must pass before commit: `swift format lint --strict --recursive packages apps`.

## Testing

A change is not complete without tests at the right layer; see the testing
strategy in [`docs/architecture/overview.md`](docs/architecture/overview.md).

- New logic: unit tests.
- A change to a pipeline stage: an integration test and an updated eval report.
- A change to insertion: a run of the insertion matrix.
- A user-facing flow: the persona eval for that flow.
- A change that can move a Tier 0 number (engine, model, pipeline stage, corpus): a new `packages/ReechoEvals/Reports/tier0-baseline.md` from `scripts/run-evals.sh`, run by hand on a Mac; CI runs only what needs no audio or model. How to run it, and the persona evals, is in [`testing/README.md`](testing/README.md).
- Line coverage on `ReechoCore` and `ReechoEvals` may not drop below the 90% floor enforced in CI (`scripts/check-coverage.sh <package-dir> 90`).
- A bug fix starts with a test that fails for that bug.

## Commits and pull requests

- Conventional commit prefixes: `feat`, `fix`, `docs`, `test`, `refactor`, `chore`, `perf`.
- A pull request links its issue, describes how it was verified and attaches evidence (test output, eval report, screen recording for UI).
- CI is manual-only for now (no Actions budget for macOS runners). Run `scripts/ci-local.sh` on macOS on the final commit and include its result in the pull request; nothing merges without it.

## Licence

Contributions are licensed under Apache-2.0. Do not copy code from projects
with incompatible licences (for example GPL).

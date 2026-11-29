# Contributing

## Your first change

Start with an [open issue](https://github.com/Shreyasdbz/reecho/issues) or open
a [bug or feature request](https://github.com/Shreyasdbz/reecho/issues/new/choose).
For a vulnerability or private data exposure, use [private reporting](SECURITY.md).
Fork the repository, make a branch from `main`, and open a pull request from
that branch. Use invented text in fixtures, screenshots and logs.

The app runs on macOS 14 or later. Building it requires Xcode 26 or later
and XcodeGen. See [local build and debug controls](apps/mac/README.md).
You can work on the [website](apps/web-gtm/README.md), documentation and
platform-independent tooling on other platforms.

## Extension points

| If you want to change… | Start here | Verify the change |
| --- | --- | --- |
| What happens to a dictation | Implement a [Stage](packages/ReechoCore/Sources/ReechoCore/Pipeline/Stage.swift) with a stable ID. Register it in [the dictation pipeline](packages/ReechoCore/Sources/ReechoCore/Engines/SpeechEngine.swift) at the point where its input is available. | Exercise the stage and its neighbors in a scripted pipeline. Follow the eval requirements below. |
| Speech recognition | Implement [SpeechEngine](packages/ReechoCore/Sources/ReechoCore/Engines/SpeechEngine.swift) in an engine package. [ReechoParakeet](packages/ReechoParakeet) is the existing adapter. | Check empty audio, preparation and cancellation, then run the speech evals. |
| Insertion in a particular app | Reproduce with invented text and check the bundle ID against [InsertionProfiles](packages/ReechoCore/Sources/ReechoCore/Insertion/InsertionProfile.swift). | Add a profile test and run the [insertion matrix](testing/insertion-matrix) in the affected app, including focus changes. |
| Shortcuts, the pill or settings | Put state transitions in [Core/Interface](packages/ReechoCore/Sources/ReechoCore/Interface) and platform rendering in the [Mac target](apps/mac/Reecho). | Test the state in Core and use the [debug controls](apps/mac/README.md) to exercise the UI. |

Read the [architecture overview](docs/architecture/overview.md) before choosing
an extension point. A network call in the Mac app needs an architecture decision
record. Speech recognition runs on the device. A person can choose an iCloud Drive library for saved memos.

## Where things go

- Project-level planning (research, architecture, decisions): `docs/`.
- Epics and tasks live in [GitHub issues](https://github.com/Shreyasdbz/reecho/issues). Open an issue for untracked work. Maintainers also track status on the [project board](https://github.com/users/Shreyasdbz/projects/10).
- A design decision that is hard to reverse gets an ADR in `docs/architecture/decisions/`.

## Issues

Keep them few and well scoped. Each issue states the outcome, the acceptance
criteria and what is out of scope. Epics list their child issues. Maintainers update status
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
- A user-facing flow: run its persona eval and apply the [interface review criteria](docs/design/interface-review.md) to the changed screens and copy.
- A change that can move a Tier 0 number (engine, model, pipeline stage, corpus): a new `packages/ReechoEvals/Reports/tier0-baseline.md` from `scripts/run-evals.sh`, run by hand on a Mac; CI runs only what needs no audio or model. How to run it, and the persona evals, is in [`testing/README.md`](testing/README.md).
- Line coverage on `ReechoCore` and `ReechoEvals` may not drop below the 90% floor enforced in CI (`scripts/check-coverage.sh <package-dir> 90`).
- A bug fix starts with a test that fails for that bug.

## Commits and pull requests

- Conventional commit prefixes: `feat`, `fix`, `docs`, `test`, `refactor`, `chore`, `perf`.
- A pull request links its issue, describes how it was verified and attaches evidence (test output, eval report, screen recording for UI).
- CI is manual-only for now (no Actions budget for macOS runners). Run `scripts/ci-local.sh` on macOS on the final commit and include its result in the pull request; nothing merges without it.

## Merging and releases

GitHub requires a pull request and resolution of review conversations for
`main`. The branch rules block deletion and force pushes. The maintainer
reviews the diff and records a passing `macOS local CI` status on the tested
PR head before merging. A new commit needs a new status.

For an outside contribution, review the build scripts, dependency changes
and workflows before running them. Use a disposable Mac environment without
personal keychains, API tokens or release credentials. Run
`scripts/ci-local.sh` in a clean checkout of the PR head. Save its exit status,
test output and `git rev-parse HEAD`. Once the run passes, the maintainer
publishes the status from a trusted shell with repository write access.
Replace `TESTED_SHA` with the full commit that passed.

```sh
gh api --method POST repos/Shreyasdbz/reecho/statuses/TESTED_SHA \
  -f state=success -f context='macOS local CI' \
  -f description='scripts/ci-local.sh passed on macOS'
```

Include the verification evidence in the PR. The merge rule checks the status
on that commit. Contributors can open PRs without access to release credentials.
Release signing and notarization happen separately through the
[distribution procedure](docs/product/macos-distribution.md). For a user-facing release, publish a short [blog update](apps/web-gtm/README.md#publish-a-blog-update) explaining what changed and where to find it. When a release adds a workflow or changes what the app stores, update the homepage and guide with the shipping behavior and current screenshots.

## Licence

Contributions are licensed under Apache-2.0. Do not copy code from projects
with incompatible licences (for example GPL).

# Persona run: 2026-11-27, main at e15a488

| | |
| --- | --- |
| Build | `apps/mac`, Debug configuration, unsigned (`CODE_SIGNING_ALLOWED=NO`), from `main` at `e15a488` |
| Machine | Apple M4 Pro (Virtual), macOS 26.6.2 |
| Run by | an AI agent (Devin) driving the desktop with mouse, keyboard and screenshots |
| Evidence | the screenshots in this directory and `app.log` (`log stream`, subsystem `app.reecho.mac`) |

## What this machine could not do

- **No microphone.** The machine has no audio input device, so every step
  that says **Say** is `blocked`, and so is everything that depends on a
  dictation having happened. No text was dictated in this run.
- **Sound output was not observed**, so sound cues cannot be scored here.
- **Permissions were not granted.** Granting Accessibility and Input
  Monitoring in System Settings was not done in this run, so the hotkey and
  insertion with permissions in place were not exercised. Insertion with
  permissions granted is covered separately by
  [`testing/insertion-matrix`](../../../insertion-matrix/README.md).
- **The model was already installed** (`~/Library/Application
  Support/Reecho/Models`), so the first-run download was not observed.
  Permissions were reset with `tccutil reset` as the scenarios ask.

## What the build does not have yet

`main` at this commit has no onboarding window, recording pill, sounds, hotkey
setting or health surface: they are the subject of issue #11. Criteria about
them are scored `not built`.

## Result

| Scenario | pass | fail | not built | blocked | Scenario passes |
| --- | --- | --- | --- | --- | --- |
| [1 First-time user](01-first-time-user.md) | 0 | 0 | 6 | 6 | no |
| [2 Developer](02-developer.md) | 0 | 0 | 1 | 9 | no |
| [3 Permission denied](03-permission-denied.md) | 1 | 2 | 3 | 4 | no |
| [4 Non-English](04-non-english.md) | 1 | 0 | 1 | 7 | no |

No **must** criterion was observed to fail; none was observed to pass either.
What was seen is in the scenario files. The two things a user would trip over
today: nothing in the app says that the microphone was denied, and the
Accessibility request is the bare system dialog with no reason given first.

These runs should be repeated on a Mac with a microphone once issue #11 has
landed.

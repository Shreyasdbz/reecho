# Persona run: 2026-11-27, main at ab9f331

This run replaces [`2026-11-27-e15a488`](../2026-11-27-e15a488/README.md) as
the current one: issue #11 (onboarding, pill, menu, health surface) landed
between the two.

| | |
| --- | --- |
| Build | `apps/mac`, Debug configuration, unsigned (`CODE_SIGNING_ALLOWED=NO`), app sources as on `main` at `ab9f331` |
| Machine | Apple M4 Pro (Virtual), macOS 26.6.2 |
| Run by | an AI agent (Devin) driving the desktop with mouse, keyboard and screenshots |
| Evidence | the screenshots in this directory and `app.log` (`log stream`, subsystem `app.reecho.mac`) |

## How speech was supplied

The machine has no audio input device. The app was launched with
`REECHO_DEBUG_AUDIO=<file>`, so every dictation took a corpus recording in
place of the microphone while the hotkey, pipeline, pill and insertion ran as
in normal use. The hotkey was held with a synthetic `⌃⌥` key press of 10 s
(5 s for the silent file). Files, from `testing/corpus/work/wav`:

| File | Reference transcript |
| --- | --- |
| `clean-2961-960-0001.wav` | the influence with the timaeus has exercised upon posterity is due partly to a misunderstanding |
| `nospeech-silence.wav` | (none) |
| `es-10027710469591428283.wav` | Milenios atrás, un hombre llamado Aristarco comentó que el Sistema Solar giraba en torno al Sol. |

So the sentences are not the ones in the scripts, and criteria that depend on
the script's exact words are scored against these references instead.

## What this run could not show

- **The microphone itself.** With the debug file in place, setup showed
  "Microphone allowed" with no system prompt, and denying the prompt later
  changed nothing visible. What a real user sees when the microphone is
  denied is `blocked`.
- **Sound.** Sound output was not observed.
- **Level animation.** Only still screenshots were taken.
- **A second key during a hold.** The tool driving the keyboard cannot press
  Escape while it holds the hotkey.
- **System language.** macOS stayed in English.

Times quoted in the scenario files are differences between `app.log`
timestamps for a single dictation in a Debug build. They are observations of
this run, not baseline figures; the baseline is
[`packages/ReechoEvals/Reports/tier0-baseline.md`](../../../../packages/ReechoEvals/Reports/tier0-baseline.md).

## Result

| Scenario | pass | fail | not built | blocked | not run | Scenario passes |
| --- | --- | --- | --- | --- | --- | --- |
| [1 First-time user](01-first-time-user.md) | 10 | 1 | 0 | 1 | 0 | no |
| [2 Developer](02-developer.md) | 2 | 1 | 0 | 2 | 5 | no |
| [3 Permission denied](03-permission-denied.md) | 3 | 1 | 0 | 4 | 2 | no |
| [4 Non-English](04-non-english.md) | 3 | 0 | 0 | 1 | 5 | no |

Findings a user would trip over:

1. **Must criterion 3.7 failed.** After Accessibility was revoked for the
   running app (`tccutil reset Accessibility app.reecho.mac`), mouse clicks
   stopped reaching any app until Reecho was quit. Seen once; details in
   [scenario 3](03-permission-denied.md).
2. With the debug file source, the microphone step in setup reported
   "Microphone allowed" without macOS having asked, and the real prompt
   appeared at the second launch, outside setup. Whether this happens with a
   real microphone was not established.
3. The dictation keys are fixed (`fn` or `⌃⌥`); criterion 2.1 expects them to
   be changeable.

To repeat on a Mac with a microphone: the `blocked` rows, and everything
marked `not run`.

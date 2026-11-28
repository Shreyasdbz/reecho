# Persona evals

Scripted walks through Reecho as particular people would use it, with pass
criteria that a person or an AI agent driving the Mac can run and score. They
cover what the corpus eval cannot: onboarding, permissions, the first
dictation, and what the app says when something is wrong.

- [`personas.md`](personas.md): who the people are.
- [`scenarios/`](scenarios): one script per persona.
- [`runs/`](runs): recorded runs, one directory per build.

The scenarios are written against the Tier 0 behaviour in
[`docs/product/feature-set.md`](../../docs/product/feature-set.md) and issue
#11 (recording pill, menu, sounds, onboarding for permissions, model download
and hotkey test, health surface for lost permissions). Where the build under
test does not have a behaviour yet, the criterion is scored `not built`, not
skipped, so the gap stays visible.

## Running a scenario

1. Build the app (`apps/mac/README.md`) and note the commit.
2. Put the Mac in the scenario's starting state. Each script lists the exact
   commands (`tccutil reset …`, deleting the model directory, and so on).
3. Follow the steps in order, as the persona: use only what the persona knows.
   If the script says the persona does not read documentation, do not use
   knowledge from the repository to get past a step.
4. Score every criterion and write the run record.

Speech: a step that says **Say** needs sound at the microphone. A person
speaks the sentence. An agent plays the named corpus recording
(`testing/corpus/audio`, see [`../README.md`](../README.md)) into a virtual
input device. On a machine with no input device at all, a Debug build can be
launched with `REECHO_DEBUG_AUDIO=<wav file>`: each dictation then takes that
file in place of the microphone (export the corpus as WAV with
`reecho-eval export`). The record must say that this was done, which file was
used, and that the sentence differs from the one in the script. Criteria about
the microphone itself (its permission, its level) stay `blocked`.

## Scoring

Each criterion gets exactly one of:

| Score | Meaning |
| --- | --- |
| `pass` | Observed, and it met the criterion as written. |
| `fail` | Observed, and it did not. Say what happened instead. |
| `not built` | The build has no such behaviour yet. Name the issue that will add it. |
| `blocked` | Could not be exercised on this machine (for example no microphone). Say why. |
| `not run` | Could have been exercised but was not attempted in this run. Say why. |

A scenario passes when every criterion is `pass`. Anything else is reported as
counts per score; a `fail` on a criterion marked **must** fails the scenario
whatever the other scores are. **Must** criteria are the ones where a real user
would lose text or be left with no way forward.

Timing criteria are measured with a stopwatch or screen recording from the
action named to the result named; record the measured value, not only the
score.

## Run records

One directory per build under `runs/`, named `<date>-<commit>`, with a
`README.md` (machine, macOS version, build configuration, who or what ran it,
what the machine could not do) and one file per scenario listing every
criterion with its score and the evidence: what was seen, a screenshot, or a
log line (`log stream --info --predicate 'subsystem == "app.reecho.mac"'`).
A run record never states a criterion as passed without evidence.

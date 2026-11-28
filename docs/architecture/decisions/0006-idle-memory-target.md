# ADR 0006: Idle memory target follows the size of the loaded model

Status: accepted, 2026-11-27

## Context

The architecture overview set "idle memory, default engine loaded: under
400 MB" before any engine existed. ADR 0004 recorded that the first working
build did not meet it (504 MB, debug build, one reading) and left it as open
work. Issue #11 asked for a measurement on a release build and for either a fix
or a recorded change of target.

Measured on 2026-11-27 with `footprint`, release build of the app, Apple M4 Pro
(Virtual), 16 GB, macOS 26.6.2:

| State | `phys_footprint` |
| --- | --- |
| App running, model not loaded (setup open at its first step) | 21 MB |
| Model loaded, idle, three readings 45 s to 85 s after launch | 507 MB each |
| Peak during load | 561 MB |

The 486 MB the model adds is dirty heap (`MALLOC_SMALL`), and is about the size
of the model files on disk (470 MB, of which the encoder is 435 MB): the
weights are held in the app's memory. The app's own share is 21 MB.

Options considered:

- **Unload the model when idle and load it on the hotkey.** Meets any memory
  target, but adds the model load to every dictation after a pause, which
  breaks the latency targets and the "engines are kept warm" rule the
  overview sets for exactly that reason.
- **A smaller encoder (8-bit or palettized weights).** Would cut the footprint
  roughly in proportion. It is a different model file with its own accuracy,
  so it needs a pinned manifest and a full eval run before it can replace the
  default. Not part of this change.
- **Keep the model warm and set the target from what it costs.**

## Decision

Keep the model loaded and replace the single 400 MB figure with two targets:

- the app without a model: under 40 MB;
- with the default engine loaded: no more than 60 MB above the size of that
  engine's model files (530 MB for Parakeet v3).

## Consequences

- The overview's quality targets carry these two rows. A regression in the
  app's own memory is now visible on its own instead of hidden under the model.
- These are manual readings on one virtual machine, not an eval. The virtual
  machine may not run the model the way a physical Mac does; whether the
  Neural Engine there keeps the weights outside the process has not been
  measured. Measuring on physical hardware, and evaluating a smaller encoder,
  are open work.
- This supersedes the last memory note in ADR 0004.

# Testing

What lives here and how to run it. The rules for what a change must come with
are in [`CONTRIBUTING.md`](../CONTRIBUTING.md#testing).

| Directory | What it is |
| --- | --- |
| [`corpus/`](corpus) | The versioned eval corpus: `manifest.json` lists every recording with its source, licence, checksum, reference transcript and tags. Audio is fetched, never committed. [`corpus/vocabulary/`](corpus/vocabulary) holds the sentences and dictionary of the dictionary eval. |
| [`personas/`](personas) | Persona evals: scripted onboarding and first-dictation scenarios with pass criteria, and recorded runs. |
| [`insertion-matrix/`](insertion-matrix) | The app and field matrix for text insertion. |
| [`tier0-release.md`](tier0-release.md) | Protocol for comparing Tier 0 release evidence across two Apple Silicon Macs. |
| [`tier0-accuracy-gap.md`](tier0-accuracy-gap.md) | Balanced accuracy investigation and corpus ablations. |
| [`polish-audit.md`](polish-audit.md) | macOS interface findings, accessibility follow-up, and before/after screenshots. |
| [`spoken-snippet-sync.md`](spoken-snippet-sync.md) | Local snippet exchange checks and the two-Mac iCloud release gate. |

## What CI runs

CI downloads no audio and no model. It runs the eval code's own tests
(`scripts/check-coverage.sh packages/ReechoEvals 90`, which covers the
manifest, the audio derivations, the scoring, the target comparison and the
report with scripted engines and generated audio) and checks the committed
manifest (`scripts/fetch-corpus.py --check`: every source has an allowed
licence, every file a SHA-256 and a location, every recording a reference and
tags).

## The full eval run (manual)

Needs an Apple silicon Mac with Xcode, `xcodegen` and network access for the
corpus (about 80 MB) and, on first use, the Parakeet model (about 480 MB).
It takes a few minutes.

```sh
scripts/run-evals.sh
```

That one command:

1. fetches the corpus audio into `testing/corpus/audio` and verifies every
   SHA-256 (`scripts/fetch-corpus.py`);
2. builds `reecho-eval` (in `packages/ReechoParakeet`) in release mode;
3. runs every recording through the shipped dictation pipeline four times:
   word error rate overall and per tag, text on recordings without speech,
   warm latency p50 and p95, time per stage;
4. starts a new process for each of ten 8 to 12 s recordings: cold latency and
   engine prepare time;
5. builds the app in release mode, starts it and samples its CPU time and
   memory footprint while idle with the engine loaded, then does the same for
   the eval tool after a transcription;
6. writes `packages/ReechoEvals/Reports/tier0-baseline.md`, with each Tier 0
   target from [`docs/architecture/overview.md`](../docs/architecture/overview.md)
   marked met, not met or not measured.

Options: `--skip-app` leaves out the app build and sample, `--out FILE` writes
the report elsewhere, `--compare FILE` adds another engine's run (below), `--notes FILE` adds
observations about the run, one per line, to the report.
`PASSES`, `COLD_RUNS` and `IDLE_SECONDS` change the amount of work.
Intermediate files are in `testing/corpus/work` (ignored by git).

Commit the report only from a quiet machine, and say in the pull request which
machine it was. A number that did not come from this command does not go into
the docs ([`AGENTS.md`](../AGENTS.md)).

### What the numbers mean

- **Latency** is from the moment the finished recording is handed to the
  pipeline to the formatted text: the "end of speech to text" part of the
  target. Capture and insertion are not in it; the suite is file-driven.
  *Warm* is every pass after the first, engine loaded. *Cold* is a new process
  with the model on disk: it includes `SpeechEngine.prepare()`.
- **Word error rate** is word-level edit distance over reference words after
  `WordErrorRate.normalize`: lower case, punctuation removed, hyphens split.
  Numbers are not rewritten, so "fifteenth" against "15th" is an error; this
  affects every engine alike and is most visible under `long-form` and
  `numbers-dates`, whose references differ in how they write numbers.
- **Idle** CPU is CPU time over wall time, as a percentage of one core, and
  memory is the physical footprint (what Activity Monitor calls Memory), both
  from `proc_pid_rusage`. The eval tool’s own reading is diagnostic. Only
  Reecho.app samples count toward the app resource targets.

## Studio Draft Notes (manual)

With the existing Studio fallback model installed, run
`swift run --package-path packages/ReechoParakeet reecho-eval draft-notes`.
The command does not download anything. See the [meeting fixture report](meetings/draft-notes-evaluation.md)
for the scoring and current decision.

## Guarded dictation cleanup (manual)

Cleanup is a Debug-only experiment in Reecho. To try it in the app,
install the local model from Models in a Debug build, then enable **Clean
Up Text** in **Dictation Pipeline**. For the CLI eval, run the deterministic
corpus first with `reecho-eval run` (or `scripts/run-evals.sh`) and pass that
run’s JSON to:

```sh
swift run --package-path packages/ReechoParakeet reecho-eval cleanup \
  --run testing/corpus/work/run.json
```

The comparison uses the already-formatted corpus hypotheses and the same
cleanup stage and verified model as the Debug app. It also runs annotated
name and number fixtures so retention is measurable even when the corpus
contains no eligible edits. Divide `guardPasses` by `modelAttempts` when
the latter is nonzero. This is an approval rate, not an independent
meaning score. Latency excludes upstream stages and insertion. Footprint
is the baseline and process lifetime peak for this tool, not the app’s
incremental peak while the speech engine is loaded.

## Studio live preview (manual)

```sh
swift run --configuration release --package-path packages/ReechoParakeet \
  reecho-eval studio-live --audio recording.wav
```

The tool paces a local file through Studio's preview with the warmed default
engine. It reports time from capture start to first text, observed time from
each chunk's last voiced frame (or forced cut) to text, and average process CPU
as a percentage of one core. This measures software preview processing, not
microphone, ScreenCaptureKit, rendering, model loading or final-pass cost.
Use invented audio; the JSON includes the provisional text.

## The comparison run (manual)

```sh
brew install whisper-cpp
scripts/compare-whisper-cpp.py --model large-v3-turbo   # add --passes 1 where it is slow
scripts/run-evals.sh --compare testing/corpus/work/whisper-cpp-large-v3-turbo.json
```

This comparison uses the standalone whisper.cpp CLI. The Accurate profile uses the separately pinned library shipped with Reecho. The script exports the corpus
with `reecho-eval export`, so both engines get identical samples, and the
transcripts are scored by the same code.

## The dictionary eval (manual)

```sh
scripts/run-vocabulary-eval.sh
```

Runs the personal dictionary through the same tool and pipeline: no
dictionary, a plain word list, and the list with its sounds-like spellings.
It reports hard-term recall and false-flip rate for each and writes
`packages/ReechoEvals/Reports/vocabulary-parakeet-v3.md`. The run fails if the
dictionary recalls no more terms than no dictionary. The speech is synthesized
with the macOS `say` command; see
[`corpus/vocabulary/README.md`](corpus/vocabulary/README.md). Run it again
after changing the vocabulary stage, the matcher or that corpus.

## Changing the corpus

Edit `corpus/manifest.json`, raise its `version`, run
`scripts/fetch-corpus.py` and then the full run, and commit the new report
with the manifest. See [`corpus/README.md`](corpus/README.md) for the format
and the licence rules.

## Speech profiles and Studio

Run `scripts/eval-speech-profiles.sh` on a quiet Mac to compare Fast, Balanced
and Accurate on the same versioned recordings. It uses the app’s engine factory,
three passes and the same formatter for each profile. The first run downloads
the verified model files. The report is written to
`testing/corpus/work/speech-profiles.md`.

Run `swift test --package-path packages/ReechoCore --filter Memo` for memo
publication, recovery, transcription and deletion. The
[Studio persona run](personas/runs/2026-11-28-studio/README.md) covers the
Mac interface. Library tests run offline by default. For the opt-in upload and
download test against a real iCloud Drive account, follow
[ADR 0010](../docs/architecture/decisions/0010-studio-library-folders.md).

### Menu memo startup recovery (manual)

Use a disposable library with one saved memo. Quit Reecho, then launch it
without opening Studio. In a Debug build, set `REECHO_DEBUG_AUDIO` to a
nonexistent file to deterministically fail capture after preparation:

```sh
open -n --env REECHO_DEBUG_AUDIO=/path/to/nonexistent.aiff /path/to/Reecho.app
```

Choose **Start Memo** from the menu bar. Studio should show the capture error
and the saved memo without reopening the window or refreshing the library.
The failed attempt should not leave a draft or a Stop action behind.

### Clipboard actions (manual)

Use a Debug build with a disposable library and no existing dictations.

1. Open the status menu and confirm **Copy Last Dictation** is disabled.
   Add two distinct dictations via `apps/mac/scripts/debug-interface.sh history="Some text"`.
   Choose **Copy Last Dictation** and paste into a scratch document. Confirm only
   the newest dictation is pasted, and no text was inserted before you pasted.
2. Open History and hover the older row. The copy button should appear without
   moving the row's text. Copy it and confirm the clipboard contains that entire
   dictation, including any text past the row's line limit.
3. In Studio, select a recording and copy another already-transcribed recording
   from its row. Paste into the scratch document and confirm the pasted text
   includes the end of that recording's transcript, not just its preview or the
   selected recording's transcript. Repeat from the recording's context menu.
4. Hover a Dictionary row with a replacement. Confirm the copy button copies the
   written replacement, as **Copy Written Text** does in the context menu.
   On all three lists, the button should briefly show a checkmark on success.
5. At the minimum window size, use Tab to reach each list and the arrow keys
   to select an item. Press ⌘C, then confirm the pasted text is the full
   selected transcript or the selected Dictionary entry’s written text.
   In Studio, focus the search field and verify ⌘C copies selected search text
   instead of a recording.
6. With keyboard navigation enabled, Tab to a row’s copy button and press
   Space. Repeat with VoiceOver: check that the button identifies the row,
   including when it isn’t selected, and announces a successful copy. With
   VoiceOver off, verify moving focus off an unselected row hides the button
   when the pointer is elsewhere.

# Architecture overview

Status: draft, 2026-11-27. Covers Tier 0 and Tier 1 of
[`product/feature-set.md`](../product/feature-set.md). Reasons for each choice
are in [`research/technical-findings.md`](../research/technical-findings.md) and
the decision records in `decisions/`.

## Shape of the system

Reecho is a native macOS menu bar app. All processing runs on the device.

```
 Hotkey ──► Session controller ──► Pipeline ──► Insertion ──► History
   │              │                   │             │
 (isolated)   state machine      stage graph    strategy chain
                  │
              UI: pill, menu, settings, sounds
```

## Repository layout

```
apps/
  mac/                 Xcode app target: UI, app lifecycle, permissions
packages/
  ReechoCore/          Swift package, no UI and no AppKit where avoidable
    Audio/             capture, resampling, level metering, VAD
    Pipeline/          stage protocol, graph, runner, per-stage timing
    Engines/           speech engine protocol and implementations
    Vocabulary/        dictionary store, retrieval, biasing, replacement
    Formatting/        rule-based formatter, optional LLM stage and guard
    Insertion/         strategies, app profiles, verification
    Storage/           history, settings, dictionary persistence
    Interface/         pill phases and motion, sounds, setup flow, health checks, menu text
  ReechoParakeet/      Parakeet v3 engine (Core ML via FluidAudio), pinned model manifest, eval tool
  ReechoEvals/         eval runner, datasets manifest, metrics, reports
docs/                  project-level planning
infra/                 release, signing and (later) hosted service config
testing/               shared fixtures and audio corpora manifests
```

Logic lives in `ReechoCore` so it is testable without launching the app. The app
target contains views and wiring only.

## Components

### Hotkey listener

Runs independently of the pipeline. A failure in transcription must not stop
the listener. Supports push-to-talk and toggle, `fn`/Globe on Apple keyboards
and a standard-modifier fallback on other keyboards by default. The Keys page
can replace both defaults with one recorded modifier or key combination.

The decision logic (`HotkeyInterpreter` in `ReechoCore/Hotkey`) is pure: key
events and timestamps in, dictation events out. The app target holds only the
event tap (`HotkeyListener`), which runs on its own thread, decides each key
synchronously and hands events to the session controller without waiting on
it. The defaults are `fn` and Control+Option, held (push-to-talk); Escape
cancels while recording. The native recording sheet pauses global bindings
while it captures keys. A modifier-only binding is captured on release, with
right-hand modifiers distinguished from their other-side equivalents. A key
combination uses a physical key code and device-independent modifiers. Core
validates conflicts before saving, including modifier-only dictation bindings
that could start when the paste-last modifiers are pressed. Saved presets
carry over, and Restore Defaults restores both global shortcuts. An active
tap needs Accessibility; with Input
Monitoring only, the tap observes but cannot consume keys.

A tap is installed only while the system would allow one of its kind
(`HotkeyTapPolicy` in `ReechoCore/Hotkey`). An active tap left in place after
Accessibility is withdrawn stops keyboard and mouse input from reaching any
app, the system does not report the withdrawal, and the trust flag a running
process reads goes stale. So the listener asks by trying: twice a second it
creates a tap like its own and discards it. When that fails the tap is removed
and a recording in progress is cancelled; when it succeeds again the tap is
reinstalled without a relaunch. A tap the system switched off is switched back
on only if the same check passes. The resulting state
(`HotkeyPermissionState`) is one of the health checks (Interface, below).
When Accessibility is missing or limited, Open leads directly to its System
Settings pane. The pill and menu tell the user to enable Reecho or add it
with the plus button.

### Session controller

One state machine owns a dictation: `idle → recording → processing → inserting →
idle`, with `cancelled` and `failed` exits. Every transition is logged with a
timestamp; the UI renders from this state only. The transcript is written to
history before insertion is attempted, so a failed insertion never loses text.

`DictationController` owns the state machine and runs the side effects of each
transition through four protocols: `DictationAudioCapture` (`RecorderCapture`
around `MicrophoneRecorder`), `DictationTranscribing` (`PipelineTranscriber`,
which runs `Pipeline.dictation(engine:)` in the `processing` state),
`DictationTextInserting` (`InsertionChain`, in the `inserting` state) and
`TranscriptHistoryRecording`. The history seam is called twice per dictation:
`record` before insertion starts, which returns once the transcript is on disk,
and `finish` with the insertion outcome. `TranscriptHistory` (Storage, below) is
the implementation the app uses.

Paste-last re-inserts the most recent transcript. It is a session of its own
without capture (`DictationController.reinsert`), so it goes through the same
insertion chain and the same states as a dictation and cannot overlap one. It is
reachable from the menu and from a global shortcut (Control+Command+V by
default, `HotkeyConfiguration.pasteLast`), which the hotkey interpreter consumes
and ignores while a dictation is under way.

### Pipeline

A directed graph of stages. Each stage declares its input and output type, is
individually switchable, and reports its latency. The settings graph view is a
rendering of this same structure, not a separate model.

Default Tier 0 graph:

```
capture → resample (16 kHz mono) → edge trim (VAD) → speech engine → rule formatter → vocabulary
```

The audio front (`ReechoCore/Audio`):

- Capture taps the default input device and collects mono samples at the device rate. Only this part needs audio hardware; it is kept thin and everything it calls is plain Swift.
- Resampling is a windowed-sinc low-pass to 16 kHz, so content above 8 kHz is removed rather than aliased.
- Edge trim is an energy detector that works on levels relative to the recording itself, so the result does not depend on the input gain: a frame is speech when it stands clear of the recording's noise floor, and the floor is the highest of the 10th-percentile frame level, 40 dB below the loudest sustained level (but that term never above -55 dBFS, so loud speech cannot hide a quieter phrase), and -90 dBFS. It removes audio before the first and after the last speech and nothing in between, so a pause never ends a recording early. A recording with no speech leaves the stage with no samples; an engine must return no text for an empty payload.
- Known limits of the energy detector, visible in `packages/ReechoEvals/Reports/edge-trim.md`: speech at or below the level of the background noise is not found, and steady noise louder than about -30 dBFS is let through. A model-based VAD can replace it behind the same stage if evals on recorded speech show the need.
- An engine states the longest recording it takes in one pass (`SpeechEngine.maximumDuration`; 15 s for Parakeet). The speech engine stage cuts a longer recording at the quietest point near the end of each span (`SpeechSegmenter`), transcribes the pieces in order and joins the text. The pieces cover the recording without overlap, so nothing is dropped or decoded twice, and a cut falls in a pause rather than at a fixed stride through a word.

The rule formatter (`ReechoCore/Formatting`) is deterministic and has no model.
It removes fillers, writes spoken numbers as digits (cardinals, ordinals,
decimals, times, currency and percentages, only where the reading is
unambiguous), capitalizes sentence starts and adds a final full stop. It adds
to what the engine produced and does not undo it: existing punctuation and
capitalization are kept, digits the engine already wrote are left alone, and
punctuation is never doubled. Filler words and number rules are per language
(`FormatterLanguage`): the language travels with the payload
(`PipelinePayload.language`, filled from the dictation language setting by
`PipelineTranscriber`), and a language without a table gets no filler removal
and no number rewriting, so "um" is removed in English and kept in Portuguese.
Number rules exist for English only. The cases and the known limits are in
`packages/ReechoEvals/Reports/formatter.md`.

The `vocabulary` stage ([ADR 0007](decisions/0007-personal-dictionary-guarded-replacement.md))
runs last and writes personal dictionary terms the user's way: an exact pass
(case, spacing, sounds-like spellings) and a similar-spelling pass that never
replaces ordinary words. It is optional in the graph, so a dictionary that
cannot be read costs no transcript. Parakeet takes no vocabulary hints, so
nothing is biased inside the engine; an engine that accepts hints will read the
same store. Recall and false flips are in
`packages/ReechoEvals/Reports/vocabulary-parakeet-v3.md`. Tier 2 adds an optional LLM stage with a fallback
guard. Denoising is an optional stage, off until an eval shows it helps the
selected engine.

### Speech engines

One protocol (`SpeechEngine` in `ReechoCore/Engines`), several implementations.
Parakeet v3 through Core ML is the default; Whisper is the alternative for
languages Parakeet lacks. Engines are loaded at launch and kept warm. Model
files are downloaded on first run with checksum verification and stored
outside the app bundle.

- `SpeechEngineStage` puts an engine into the graph. It never calls the engine for a payload without audio, so a silent recording cannot produce text. `Pipeline.dictation(engine:)` builds the default Tier 0 graph for any engine and resamples to the rate that engine asks for.
- `ModelStore` installs a model described by a `ModelManifest` (files, sizes, SHA-256) into `~/Library/Application Support/Reecho/Models`: resumable download, bounded retries, verification before use and on every load.
- Concrete engines live in their own packages so `ReechoCore` builds and tests without a model runtime. `packages/ReechoParakeet` holds `ParakeetEngine` and the pinned model manifest; the dependency, the model revision and the download hosts are recorded in [ADR 0004](decisions/0004-parakeet-v3-through-fluidaudio.md).
- Tests that need the real model are opt-in: `REECHO_REAL_MODEL=1 swift test --package-path packages/ReechoParakeet`. The Tier 0 baseline report is produced by `scripts/run-evals.sh` on the versioned corpus in `testing/corpus` (see [`testing/README.md`](../../testing/README.md)).

### Insertion

A chain of strategies selected by a per-app profile:

1. Accessibility insert on the focused element, where the app supports it.
2. Pasteboard plus paste keystroke, restoring the previous pasteboard only after the paste is observed to be consumed.
3. Synthetic Unicode key events for apps where neither works.

After inserting, the result is verified when the target exposes its text. If a
strategy fails the next one runs; if all fail, the session ends in `failed`
with the reason of each strategy, and the text stays available through the
last transcript. Secure text fields, secure keyboard input, a missing
Accessibility permission and a focused control that takes no text are detected
before attempting, and again between strategies.

The decisions are in `ReechoCore/Insertion` behind protocols
(`InsertionTargetInspecting`, `FocusedElementWriting`, `PasteboardDriving`,
`KeyEventPosting`); the app target holds only the AX, `NSPasteboard` and
`CGEvent` calls. `InsertionProfiles.measured` is the per-app table, keyed by
bundle identifier, and each entry is backed by a run of the
[insertion matrix](../../testing/insertion-matrix/README.md). The previous
pasteboard is put back once the target has read the staged text or the insert
is verified; when neither is observed the transcript is left on the pasteboard,
and a pasteboard the user changed in the meantime is never overwritten.

### Storage

Local SQLite for history and the dictionary; settings in user defaults. Storage
sits behind a protocol so iCloud sync (Tier 3) is an added implementation, not a
rewrite.

The dictionary (ADR 0007) is a second database under the same rules,
`~/Library/Application Support/Reecho/Dictionary/dictionary.sqlite`, behind
`DictionaryStore`, with JSON export and JSON, CSV or plain-list import.

History ([ADR 0005](decisions/0005-sqlite-history-store.md)) is one SQLite
database in `~/Library/Application Support/Reecho/History/`, opened through the
system SQLite library behind the `HistoryStore` protocol. It holds text only,
never audio. `TranscriptHistory` owns the rules on top of the store:

- A transcript is written with delivery `pending` and flushed to disk before
  insertion starts. The outcome then marks it `inserted` or `failed` (with the
  reason and the target app's bundle identifier). An entry still `pending` at
  launch was cut off by a crash or a kill and is marked `interrupted`.
- Search folds case, diacritics and width, and requires every word of the query.
- Retention is a setting: keep nothing, a number of days (30 by default) or
  forever. "Keep nothing" still writes before insertion and removes the entry
  once it is inserted; a transcript that was not inserted stays until it is
  pasted or the next dictation replaces it.
- Delete one and delete all remove the text from the database files, not only
  from the list.
- If the database cannot be opened the app keeps working with an in-memory
  store and says in the menu that history is not being saved.

The History page of the main window (`apps/mac/Reecho/History`) lists,
searches, copies and deletes entries and holds the retention setting.

### Interface

The pill, the menu, the sounds, setup and the health checks. What each shows is
decided in `ReechoCore/Interface` as pure Swift; the app target draws it. The
look, motion and sound choices are in
[`design/design-system.md`](../design/design-system.md) and
[`design/pill-motion-sound.md`](../design/pill-motion-sound.md). Windows use
system controls, colours and text styles; the accent and the pill's tokens are
in `ReechoCore/Design`.

- **Main window.** `MainPage` lists the sidebar pages (General, Keys,
  Dictionary, History, Sounds & Feedback, Models, Privacy, About).
  `ReechoSettings` is every setting with its stored form, read and written
  through `SettingsStorage` (user defaults in the app). `DockPresence` decides
  that Reecho is in the Dock only while the main or setup window is open.
  `HapticPlan` picks the trackpad haptic for a session transition.

- **Pill.** `PillPresenter` turns session transitions and the health report
  into one `PillPhase` (resting, recording, hands-free recording, processing,
  inserted, cancelled, nothing heard, error, attention). `PillSize`,
  `PillMotion` and `Waveform` hold the geometry, the timings (with the Reduce
  Motion variants) and the bar heights. In the app, `PillPanel` is a borderless
  non-activating `NSPanel` that cannot become key or main, joins all Spaces and
  full-screen apps, and sits at the bottom centre of the screen the pointer is
  on; `PillView` renders the phase. Live levels reach it from
  `RecorderCapture.onLevel`.
- **Sounds.** `SoundPlan` picks the cue for a transition (start, stop, error,
  cancel) and `ToneSynthesizer` renders each cue from a few sine partials at
  run time; there are no audio files. The start cue cannot be transcribed:
  `RecorderCapture` drops the head of every recording that covers the cue
  (`SoundDesign.recordingLeadIn`), and nothing is dropped when sounds are off.
- **Health.** `HealthReport.issues(for:)` turns `HealthFacts` (microphone
  permission, microphone present, hotkey permission, engine status, history
  error) into ordered `HealthIssue`s, each with a title, a detail and the
  `HealthFix` that resolves it. The app refreshes the facts every two seconds;
  the menu lists every issue with its fix, and the pill shows the first
  blocking one at rest and the cause after a failed dictation. A missing or
  corrupt model file is found by `ModelStore` verification on load, arrives as
  `SpeechEngineStatus.failed` and offers the download again.
- **Setup.** `OnboardingFlow` owns the step order (welcome, microphone,
  Accessibility, model, try it), when a step is satisfied and what its button
  does. Progress is stored in user defaults, so setup resumes where it stopped,
  and reopening it from the menu starts at the first step that is not
  satisfied. The last step is done when a real dictation has been inserted into
  the field in the setup window. The model download starts on its step, not
  before.
- **Menu and settings.** `MenuStatus` gives the status line and the menu bar
  symbol. Settings (hotkey mode, double-press lock, pill visibility, language,
  sounds, history retention, launch at login through `SMAppService`) are a window of controls over values whose
  meaning is in `ReechoCore`; `Acknowledgement.all` lists the model and library
  credits shown in the acknowledgements window.

Debug builds can hold the pill in any phase, show any health state and open
setup at any step, and can take the recording from an audio file instead of the
microphone, so the whole path runs on a Mac without one
([`apps/mac/README.md`](../../apps/mac/README.md)).

## Quality targets for Tier 0

The targets, and where the current baseline stands against them. The numbers are
from [`packages/ReechoEvals/Reports/tier0-baseline.md`](../../packages/ReechoEvals/Reports/tier0-baseline.md)
(corpus 1.0.0, a virtual Apple M4 Pro; the report says how to reproduce it).
They are to be repeated on hardware.

| Metric | Target | Baseline | Verdict |
| --- | --- | --- | --- |
| End of speech to text inserted, 10 s utterance, p50 / p95 | 400 ms / 700 ms | 157 ms / 167 ms to the formatted text; the insertion leg is not measured | not measured |
| Word error rate on our dictation set | at or below the best open-source app we measure | 4.5% against 3.3% for whisper.cpp large-v3-turbo (13.0% in the first baseline) | not met |
| Insertion success across the app matrix | 99.5%, with zero lost transcripts | not part of the eval suite; `testing/insertion-matrix` | not measured |
| Idle CPU | under 1% | 0.25% of one core | met |
| Idle memory, app without a model | under 40 MB | 21 MB | met |
| Idle memory, default engine loaded | size of the model files plus at most 60 MB (530 MB for Parakeet v3; was "under 400 MB", see [ADR 0006](decisions/0006-idle-memory-target.md)) | 506 MB; 391 MB and 505 MB in the runs for the first baseline | met |
| Empty or silent recording produces text | never | 0 of 8 recordings without speech | met |

What the baseline says about each target:

- **Latency: not measurable by the suite as written.** The target is end of
  speech to text inserted. The suite is file-driven and stops at the formatted
  text, so the verdict stays "not measured" until the app records the
  insertion leg. The target is read as engine warm: a cold start is reported
  separately (624 ms p50 for a new process, of which 466 ms is engine
  preparation) and is not what a user waits for after the first dictation.
  Long recordings are transcribed piece by piece, one after another, so the
  time grows with the length: over all speech the warm p95 is 482 ms and the
  longest run 1131 ms.
- **Word error rate: not met.** "Our dictation set" is the versioned corpus in
  `testing/corpus`. The first baseline stood at 13.0%, most of it from two
  defects that issue #29 fixed: quiet speech was discarded by the edge trim
  stage before the engine saw it (72.6%, now 2.2% against 1.3%), and
  recordings of more than a minute lost passages (18.4%, now 3.6% against
  3.0%). The last row did not move: no recording without speech produced
  text, where whisper.cpp wrote text for all 8. What remains of the gap is
  recognition and formatting: numbers and dates (12.2% against 8.0%),
  technical terms and proper nouns (11.7% against 8.3%) and French (9.0%
  against 3.6%). Parakeet is ahead on accented speech. The target is kept.
- **Insertion success: not measured by the suite.** It stays with the manual
  matrix in `testing/insertion-matrix`.
- **Idle memory: met, but not settled.** Every run is inside the ADR 0006
  target, but the footprint with the engine loaded differed by more than
  100 MB between runs on the same virtual machine, so the figure needs a
  measurement on hardware before anything is built on it.
- **Idle CPU: met.** The suite measures CPU time as a share of one core, and
  the target is read that way.

## Testing strategy

| Layer | What it covers | Where |
| --- | --- | --- |
| Unit | Stage logic, formatter rules, state machine transitions, dictionary matching | `packages/ReechoCore/Tests` |
| Integration | Full pipeline with a scripted engine in `packages/ReechoCore/Tests`; with the real engine in `packages/ReechoParakeet/Tests`, opt-in (`REECHO_REAL_MODEL=1`) | both |
| Evals | WER, latency, vocabulary recall and false-flip rate, hallucination on silence, across a versioned audio corpus | `packages/ReechoEvals` |
| Insertion matrix | Real insertion into a list of target apps on a macOS machine | `testing/insertion-matrix` |
| Persona evals | A coding agent drives the built app through scripted user journeys (onboarding, first dictation, correction) and grades the outcome against a rubric | `testing/personas` |
| UI | Pill phases, setup steps, health and menu text as unit tests of `ReechoCore/Interface`; the views are checked by hand with the debug hooks. Snapshot tests are not written yet | `packages/ReechoCore/Tests`, `apps/mac/scripts/debug-interface.sh` |

Rules: coverage on `ReechoCore` has a floor enforced in CI; a change to a
pipeline stage must include or update an eval result; eval reports are committed
(`packages/ReechoEvals/Reports`) so regressions are visible in review.

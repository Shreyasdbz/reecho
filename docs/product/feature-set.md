# Feature set

This inventory includes released features and planned work. The [roadmap](roadmap.md)
tracks the active tier and its exit checks. The personal dictionary, Studio
meetings and selected-folder storage already ship while Tier 0 validation continues.

See the [Reecho 0.6.0 release notes](releases/0.6.0.md) for this release candidate.

## Principles

1. Local by default. No audio or text leaves the device unless the user chooses a synced library or shares a meeting transcript with an authorized assistant. Remote model endpoints are proposed below.
2. Never lose the user's words. Every dictation is recoverable.
3. Lightweight. Idle cost is measured and has a budget.
4. Measured quality. Every pipeline stage has an eval; a stage that does not improve its metric is off by default.
5. Open. The pipeline is visible and replaceable.

## Tier 0: dictation core

| Feature | Notes |
| --- | --- |
| Menu bar app | Record opens Start Memo and Start Meeting; Copy Last Dictation copies the latest dictation without inserting it. Open Reecho and Quit Reecho remain available, with recording controls during a session. No Dock icon unless a Reecho window is open; launch at login |
| Main window | Stable sidebar with Library, Settings and Help, subtle selection and hover feedback, and last-page restoration. ⌘K jumps to pages or capture actions; ⌘1–3 opens Studio, History and Dictionary. Search Settings by control name or common terms |
| Design system | Tokens for colour, type, spacing, motion, sound and haptics; original icon and glyphs ([design system](../design/design-system.md)) |
| Push-to-talk and toggle hotkeys | Record a modifier-only key or key combination; `fn` and Control-Option by default |
| Dictation pill | General › Dictation controls the floating pill independently of the Studio recording indicator. It shows distinct listening, processing and completion states. During processing, a small passive indicator can appear beside the caret or focused field instead. Secure fields and unreliable or missing bounds keep the floating pill in place. Reduce Motion holds the processing dots still. The pill is draggable anywhere on screen with per-display position memory and shake-to-reset to bottom centre. |
| Local transcription | Parakeet v3 default, Whisper optional; model kept warm |
| Voice memo Studio | Memo and Meeting cards in the empty Studio; compact toolbar actions when the library has recordings. A one-line recording bar with input level, elapsed time, live transcript and Stop & Save remains available while you browse, using icons when space is tight. Search the local, iCloud Drive or chosen library by title or downloaded excerpts, then play the recording, copy the full transcript from its row, or share the transcript |
| Speech profiles | Fast, Balanced and Accurate with explicit model installation; Balanced preserves the original engine |
| Reliable insertion | Per-app strategy chain, verified, with fallback |
| Stream dictation text | General settings, off by default. Supported TextEdit documents and Stickies notes receive eligible single- or multi-line dictation in short bursts with one Undo. Other editors use their usual one-shot insertion; secure fields are never written to. |
| Rule-based formatting | Punctuation, capitalization, numbers, filler removal |
| History | Local transcripts with app icons, relative time, word counts, text search and delivery filters. In History and Studio, select a row and press ⌘C to copy its full transcript. Row copy buttons appear on hover, selection or keyboard focus, and stay visible with VoiceOver. History also supports re-insertion, adding a Dictionary word, and configurable Paste Last and retention |
| Onboarding | Permissions (microphone, accessibility), model download, optional hotkey practice, then the main window opens to Quick Guide with a skippable tour that can take you into Studio |
| Sound and motion | Start, stop, error cues; pill transitions |
| Software updates | Manual checks by default, optional daily or weekly checks and automatic installation. Signed appcast and release packages. |
| Health surface | Permission loss with a direct link to Accessibility settings, missing model, secure input field |

Open exit criteria for the next public release: meet the latency, accuracy and
insertion success targets in the [architecture overview](../architecture/overview.md)
on at least two physical Apple Silicon Macs using a microphone, and complete
signing and notarization. These checks do not block Tier 1 development.

The [release website](../architecture/decisions/0008-direct-release-website.md), GitHub Releases and the regular in-app updater distribute the same signed Mac build. See the [direct release checks](macos-distribution.md).

## Tier 1: personalization

| Feature | Notes |
| --- | --- |
| Personal dictionary | Search terms, sounds-like spellings and replacements; filter by customization, copy the written text from a row, import and export (ADR 0007), and opt in to per-library sync (ADR 0010). When saving a replacement for a term that starts or ends with a symbol, the editor requires a matchable sounds-like spelling, such as `dot net` for `.NET`. |
| Vocabulary biasing | Guarded replacement after the engine, measured for recall and false flips (ADR 0007). Decoder biasing waits for an engine that supports it |
| [Correction learning](correction-learning.md) | In History, choose **Review Correction…** and paste the corrected dictation. Reecho suggests one similar spelling change at a time and adds it to Dictionary only after confirmation. No background monitoring of edits. |
| [App formatting](app-formatting.md) | Assign local formatting rules by app and, optionally, by field type. No screen content is used to choose a rule. Apps without a rule keep the default formatting. |
| [Spoken snippets](spoken-snippets.md) | In Dictionary, choose **Snippets** to save and preview reusable text. Dictate “Insert snippet” followed by its name on its own. Reecho inserts the saved text as written, without reformatting it. Snippets stay on this Mac and do not affect Studio transcripts. |
| [Dictation Pipeline](dictation-pipeline.md) | See the stages in order, change the speech profile, turn optional steps on or off, and inspect the latest dictation’s stage timings. |

Correction learning ([#156](https://github.com/Shreyasdbz/reecho/pull/156)),
app formatting ([#157](https://github.com/Shreyasdbz/reecho/pull/157)),
spoken snippets ([#155](https://github.com/Shreyasdbz/reecho/pull/155)), and
Dictation Pipeline ([#158](https://github.com/Shreyasdbz/reecho/pull/158))
are merged on `main`. See the [roadmap](roadmap.md#now--personalization-acceptance)
for completed VM acceptance and remaining gates. Decoder-level vocabulary
biasing is deferred until an engine supports it.

## Tier 2: AI

| Feature | Notes |
| --- | --- |
| Guarded local cleanup and styles | Debug-only experiment, not available in Release builds. [ADR 0016](../architecture/decisions/0016-guarded-local-dictation-cleanup.md) records the exact fallback, VM results and bar for shipping. Broader styles are deferred. |
| Command mode | Speak an instruction to rewrite the selected text |
| Draft Notes in Studio | Evaluation only. The local prototype selects transcript excerpts for notes and action items. The [fixture eval](../../testing/meetings/draft-notes-evaluation.md) did not establish useful enough output to add a Studio action. |
| Video memos and captions | Studio milestone [#83](https://github.com/Shreyasdbz/reecho/issues/83). [Export timed transcripts as SRT or WebVTT or save a video copy with permanent captions](studio-meetings.md#export-captions). [Record a display or window with the microphone](studio-meetings.md#record-your-screen-beta) in a local library (macOS 15+, beta). Camera recording remains planned. |
| Studio meetings (beta) | Choose Memo or Meeting in one library. Optional local calendar title, microphone, selected call app audio (macOS 15+) or file import, live transcript previews during recording, editable and shareable notes, timed playback and per-recording speaker estimates. Rename or merge speaker labels, or correct one passage without running a new estimate. New memos can opt in to automatic classification. [Beta guide](studio-meetings.md) |
| Studio library controls | Summary subtitles with transcript fallback, saved sort and filter options, native swipe actions, and synced pins for memos and meetings. In-window ⇧⌘N (Memo) and ⌥⌘N (Meeting) shortcuts when they do not conflict with global keys. [Studio guide](studio-meetings.md) |
| Studio recording indicator | **Show Studio recording indicator** is on by default in General › Studio. A small capsule appears at the screen edge during meetings and memos, with live-level dots (static under Reduce Motion), and disappears when recording stops. Click opens the note in Studio; hover reveals Pause/Resume and Stop; drag vertically along the edge with remembered per-display position. [Interaction spec](../design/meeting-overlay.md) |
| Meeting overlay (opt-in) | General › Studio toggle, off by default; when enabled, replaces the edge indicator. Extends the floating pill to stay visible across Spaces and full-screen apps during Studio meetings with elapsed time, live input level, glanceable last transcript line, and Pause, Stop, Open Note, and Minimize controls (minimizing collapses to the edge indicator; clicking the indicator restores it). [Interaction spec](../design/meeting-overlay.md) |
| Local Studio summaries | Studio uses Apple Intelligence on macOS 26 or later when ready, or an optional local model installed by the user on Apple silicon. A ready model paraphrases the discussion and explicit next steps in one short, generated paragraph. Summaries run after Stop & Save and can also be generated from the reader. Automatic summaries can be turned off; the audio, transcript and notes are unchanged. [ADR 0015](../architecture/decisions/0015-local-studio-summaries.md) |
| Bring your own model | Local server or remote endpoint, user-supplied key, clearly marked as leaving the device |
| Local MCP server | Beta read-only stdio tools to search shared meetings and fetch their transcripts, named speakers and attributed passages. Each desktop client has a revocable, library-specific grant. [ADR 0012](../architecture/decisions/0012-local-meetings-beta.md) |

## Tier 3: sync and platforms

| Feature | Notes |
| --- | --- |
| Broader iCloud sync | Spoken snippets have opt-in folder-backed groundwork ([ADR 0018](../architecture/decisions/0018-spoken-snippet-sync.md)); two-Mac iCloud Drive delivery gates release. Settings, notes and history remain deferred. Studio memos and dictionary entries use the user-selected library described in ADR 0010. |
| Hosted sync and accounts | Paid, for cross-platform; includes the hosted backend and auth |
| Windows | |
| iOS | |

## Long-term roadmap (post-1.0)

- [Studio Read Aloud](studio-meetings.md#read-aloud) uses installed macOS voices for transcripts and summaries. [Custom personal voice](https://github.com/Shreyasdbz/reecho/issues/146) remains separate, consent-gated, and local-only; it needs an ADR.

## Out of scope for now

Team features, analytics dashboards, training our own speech model.

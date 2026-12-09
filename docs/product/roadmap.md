# Reecho roadmap

Reecho earns the next tier by making local dictation dependable. A person can
hold a key, speak, and get text at the cursor. If delivery fails, the text is
still available from history. Reliability, privacy, and recovery take
precedence over adding ways to generate or sync text.

## Open · Next public release

1. Verify the [custom shortcut on a physical keyboard](https://github.com/Shreyasdbz/reecho/issues/32). The recorder and running-process Accessibility recovery shipped. The remaining check is dictation into another app after rebinding the hardware keys.
2. Measure the [release gates](https://github.com/Shreyasdbz/reecho/issues/34)
   on two Apple Silicon Macs. Use one release candidate and the
   [release evaluation protocol](../../testing/tier0-release.md).
   The [VM follow-up](../../testing/tier0-vm-follow-up.md) reproduced the
   Balanced accuracy shortfall against the recorded comparison and verified
   automatic insertion into TextEdit, Safari, Chrome, and Stickies. It also
   verified Paste Last and fixed a case where Reecho restored the clipboard
   even though the target had not inserted the text. The signed-candidate
   matrix and live latency on two physical Macs are still open. Signing and
   notarization are also open. These checks gate the next public release,
   not Tier 1 development.
3. Fix the largest confirmed gaps one at a time. Start with lost text,
   unintended insertion, and permission failures, then use the corpus and
   live matrix to rank accuracy and latency work. Re-run the affected checks
   on each change. Do not release until the published targets hold on both
   machines and signing and notarization are complete.

Studio ships with [voice memos](https://github.com/Shreyasdbz/reecho/issues/80),
[user-selected libraries](https://github.com/Shreyasdbz/reecho/issues/81) and
[local model selection](https://github.com/Shreyasdbz/reecho/issues/82) in
the recording and transcription core. Ordinary dictation keeps its existing
privacy and persistence behavior. [Video memos and timed captions](https://github.com/Shreyasdbz/reecho/issues/83)
include [local caption export](studio-meetings.md#export-captions) to sidecars or a video copy and [screen recording](studio-meetings.md#record-your-screen-beta) with microphone audio in a local library. Screen recording remains beta until hardware verification; camera capture is follow-up work.

[Reecho 0.5.1](https://github.com/Shreyasdbz/reecho/releases/tag/v0.5.1) ships on the regular updater. [Studio](studio-meetings.md) generates short on-device summaries for memos and meetings and shows them in the recordings list. The list remembers sort and filter choices, and the main window has keyboard shortcuts to start a memo or meeting. The meeting overlay is optional. Studio can capture a selected call app with the microphone on macOS 15 or later.

Meeting capture and speaker estimates remain beta. The [0.4.3 speaker evaluation](../../testing/meetings/speaker-evaluation-0.4.3.md) identified short and overlapping replies as follow-up cases. A [split synthetic evaluation](../../testing/meetings/speaker-holdout.md#follow-up-tuning-and-held-out-comparison) found no change worth shipping: shorter minimums traded short-reply recall for overlap and boundary errors, and looser clustering merged distinct speakers. Independent human recordings and a sustained headphone call with physical reconnects remain open in [#94](https://github.com/Shreyasdbz/reecho/issues/94).

The [0.3.0 interface review](https://github.com/Shreyasdbz/reecho/issues/87) covers finding and playing a memo, choosing storage, and first-run permission prompts. The clean guest inserted the test phrase in TextEdit. [Two-physical-Mac iCloud delivery](https://github.com/Shreyasdbz/reecho/issues/85) and the [scheduled installation and History checks](https://github.com/Shreyasdbz/reecho/issues/51) remain open.

Release builds of the macOS app are distributed directly through the website
and GitHub. The [macOS release guide](macos-distribution.md) covers signing,
notarization, and clean-install checks.

## Now · Personalization acceptance

[Spoken snippets](https://github.com/Shreyasdbz/reecho/pull/155),
[correction learning](https://github.com/Shreyasdbz/reecho/pull/156),
[app formatting](https://github.com/Shreyasdbz/reecho/pull/157), and the
[Dictation Pipeline](https://github.com/Shreyasdbz/reecho/pull/158) are merged
on `main`. The [VM acceptance checks](../../testing/insertion-matrix/tier1-acceptance.md)
are complete:

1. **Snippets and Dictionary:** The synthesized cue and near-miss eval,
   Dictionary discovery and accessibility checks, and [direct multiline insertion
   and History recovery](../../testing/insertion-matrix/spoken-snippet-recovery.md)
   are complete. Live-microphone checks remain a public-release gate.
2. **Correction review:** [Verified](https://github.com/Shreyasdbz/reecho/pull/161)
   the affected rule and spelling, guidance when a correction cannot be
   learned, and explicit confirmation before Dictionary changes.
3. **App formatting and pipeline:** Verified field-specific precedence and
   app-wide fallback in real fields, plus stage search, toggle behavior,
   and the timing scope. [Spoken numbers](https://github.com/Shreyasdbz/reecho/pull/168)
   use the same Format Text stage and controls.

Decoder-level vocabulary biasing remains deferred until an engine supports it.

## Later · AI, then sync and platforms

[Studio Read Aloud](studio-meetings.md#read-aloud) is the stock-system-voice
slice of [#146](https://github.com/Shreyasdbz/reecho/issues/146). Personal Voice
and custom speech models are outside this slice.

Trial local AI stages behind the existing pipeline seams. Each stage needs a
measurable benefit, an acceptable latency and memory cost, and a fallback that
preserves the original words. Cross-device and hosted work follows only
after the preceding tier clears its gates. Any new network call needs an ADR.

[Spoken snippet sync groundwork](../architecture/decisions/0018-spoken-snippet-sync.md)
is the first broader sync slice of [#4](https://github.com/Shreyasdbz/reecho/issues/4).
Create the sync folder on the first Mac and join it on the others. The
opt-in folder transport can be verified with local replicas; real delivery
in both directions on two Macs using iCloud Drive is a release gate. No other
dictation settings or user data are included.

[Guarded local dictation cleanup](../architecture/decisions/0016-guarded-local-dictation-cleanup.md)
remains Debug-only: the VM eval delivered no useful edits and missed the
eligible-input latency target. Keep it out of Release builds until it shows
a benefit over deterministic formatting and meets the safety and resource
criteria in the ADR.

**Draft Notes in Studio** is on hold after the [local model fixture eval](../../testing/meetings/draft-notes-evaluation.md).
Improve useful note selection and distinguish commitments from discussion
before adding review or saving to Studio.

## Insertion feedback

[Near-target processing feedback](https://github.com/Shreyasdbz/reecho/issues/104)
uses a passive indicator beside a reliably located, non-secure focused field.
The ordinary pill stays in place when a target cannot be verified.

## How decisions and work are recorded

- The [feature set](feature-set.md) owns scope. The
  [architecture overview](../architecture/overview.md) owns the quality
  targets. The [GitHub board](https://github.com/users/Shreyasdbz/projects/10)
  owns issue status and acceptance evidence.
- Keep each change tied to one outcome. Put decisions in core and macOS
  integration in the app. Put difficult-to-reverse decisions in ADRs, and
  update the owning documentation in the same change.
- Require the repo's macOS checks and scenario evidence at review. Keep
  recordings, personal transcripts and local diagnostics out of Git.
- Turn incoming feature requests into a clear outcome, rank them against the
  current tier, and defer those that require a later tier. The director can
  veto a decision or change priorities.

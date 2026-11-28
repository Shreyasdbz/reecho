# The recording pill: states, motion and sound

Status: 2026-11-27, written with the first implementation (issue #11). The
values quoted here are the ones in `packages/ReechoCore/Sources/ReechoCore/Interface`
(`Pill.swift`, `Sounds.swift`); when they change there, change them here.

## Reference

The owner's brief is a pill that feels like Wispr Flow's. The interaction is
modelled on what Wispr documents publicly in its help centre
(<https://docs.wisprflow.ai>, the articles on the Flow Bar, setup, hands-free
mode and sound effects, read 2026-11-27):

- a small bar at the bottom centre of the screen that is always there once setup is done and hidden before;
- it widens into a waveform while you speak and shows a different animation while the text is prepared;
- it stays put across Spaces and over full-screen apps, and follows the display in use;
- in hands-free mode it carries a cancel and a stop control, and Escape cancels;
- a short sound marks the start and the end;
- setup walks through permissions, then a shortcut test, then a practice dictation.

Nothing of theirs is used: no artwork, logo, name, wording or audio. The pill
is drawn with SwiftUI shapes and SF Symbols, and the sounds are synthesized in
code.

## States

One `PillPhase` at a time, decided by `PillPresenter` from session transitions
and the health report.

| Phase | When | Shows | Size (pt) | Lasts |
| --- | --- | --- | --- | --- |
| resting | idle, nothing wrong | a short dark capsule; grows under the pointer; a click starts a hands-free dictation | 44 × 9 (64 × 22 hovered) | until something happens |
| recording | key held | nine bars following the input level | 84 × 30 | while held |
| recording, locked (hands-free) | a double press of the key, toggle mode, or started by a click | cancel button, a small lock, bars, stop button | 150 × 30 | until a press of the key, stop or Escape |
| processing | key released, engine and formatter running | the same bars as a travelling wave | 84 × 30 | until the text is in |
| inserted | text verified or pasted | a check mark | 44 × 30 | 1.1 s |
| cancelled | Escape or cancel | a cross | 44 × 30 | 0.7 s |
| nothing heard | the recording had no speech | "Didn't catch that" | 148 × 30 | 1.6 s |
| error | a dictation failed | warning sign, the reason, and the fix if a health issue explains it | to fit, at most 400 × 32 | 6 s or a click |
| attention | idle and a blocking health issue exists | warning sign, the issue, its fix button | to fit | until fixed |

### Double press to lock

In push-to-talk mode a double press of the key locks the recording so it runs
with no key held (`HotkeyInterpreter`, on by default, one setting turns it
off). Holding the key works as before.

- The first press starts recording at once, as a hold does.
- A release sooner than the minimum hold (0.2 s) does not cancel straight
  away. The interpreter waits 0.3 s (`doublePressInterval`) for a second press.
- A second press inside that time locks the recording: the pill changes to the
  locked form and the menu bar item to `lock.circle.fill`. Nothing is
  cancelled and no second start sound plays, so the two taps make one
  dictation and one start cue.
- Only the same shortcut pressed again counts. A different one (fn, then
  Control-Option) cancels the tap and starts its own hold.
- No second press: the recording is cancelled when the time is up, as a short
  tap always was, only 0.3 s later.
- A locked recording ends with the next press of the key (so a double press
  ends it too; its second press is swallowed and starts nothing), the pill's
  stop button, or Escape, which cancels.

Menu bar symbols: `waveform` idle, `waveform.circle.fill` recording with the
key held, `lock.circle.fill` recording locked, `ellipsis.circle` working,
`exclamationmark.triangle` for an error or a blocking health issue.

### Visibility

A setting (`PillVisibility`, decided by `PillPresenter.isVisible`):

- **Always** (default): the pill is there whenever setup is done.
- **Only while dictating**: the pill appears when a dictation starts and
  leaves 3 s (`PillTiming.linger`) after it ends. An error stays for its own
  time, and the attention phase still appears for as long as a blocking health
  issue exists, so a broken setup is never hidden. With the pill gone there is
  nothing to click; dictation starts from the key or the menu.

A paste-last session runs through the same states but shows no recording phase
and plays no start sound, because nothing is recorded.

Health issues and their fixes (`Health.swift`): microphone not allowed (ask, or
open Microphone settings), no microphone (open Sound settings), Accessibility
missing (ask), model unavailable or corrupt (download again). The menu shows
the same list, so the pill and the menu never disagree.

## Motion

- Size changes use one spring (response 0.34 s, damping 0.78): quick, with a
  slight overshoot, so the pill reads as one object changing shape rather than
  views being swapped. Content cross-fades in 0.14 s inside it.
- The waveform is nine bars in an arch (centre bars taller). The level is the
  recorder's own meter, smoothed, and stretched so normal speech fills the
  pill; each bar gets repeatable per-tick noise so neighbours move against each
  other the way speech does. Silence is a row of dots, so it is obvious when
  the microphone hears nothing.
- Processing reuses the bars as a wave travelling left to right: the same
  object, visibly in a different mode, with no spinner.
- The check mark is drawn as a stroke; an error gives one short sideways shake.
- The panel never moves during a session. It is placed at the bottom centre of
  the screen under the pointer when a recording starts and rechecked at rest.

Reduce Motion (`PillMotion(reduceMotion: true)`): no spring and no shake, sizes
change at once with a 0.2 s cross-fade, the bars keep a fixed arch whose height
follows the level, the processing bars hold still, the check mark appears
whole. Every state stays distinguishable without movement.

## Sound

Four cues, each a few sine partials with a short attack and release, rendered
at 44.1 kHz by `ToneSynthesizer` when the app starts. No audio file is shipped.

| Cue | Notes | Length | Peak gain |
| --- | --- | --- | --- |
| start | D5 then A5, rising fifth | 0.12 s | 0.16 |
| stop | A5 then D5, the same fifth falling | 0.135 s | 0.15 |
| error | B♭3 then A3, low falling semitone | 0.28 s | 0.18 |
| cancel | one note gliding 520 Hz to 330 Hz | 0.11 s | 0.13 |

Choices: start and stop are a matched pair so the ear learns them as "open" and
"closed"; error is low and slower so it cannot be mistaken for either; cancel
is a single soft slide, the least assertive of the four. Gains are well under
full scale so the cues sit below system alert volume. One setting turns all of
them off.

The start cue must not end up in the transcript. It plays as recording starts,
and `RecorderCapture` drops the head of the recording that could contain it
(the cue's length plus 0.04 s for the output device, `SoundDesign.recordingLeadIn`).
With sounds off nothing is dropped. The cost is that speech in the first
0.16 s after the key goes down is not recorded while sounds are on.

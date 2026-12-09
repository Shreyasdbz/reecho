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
| recording | key held | nine bars following the input level, with a violet-maroon centre | 84 × 30 | while held |
| recording, locked (hands-free) | a double press of the key, toggle mode, or started by a click | cancel button, a small lock, bars, stop button | 150 × 30 | until a press of the key, stop or Escape |
| processing | transcribing, formatting or inserting the transcript | a segmented signal inside a short track | 84 × 30 | until delivery finishes |
| inserted | text verified or pasted | a check in an accent disc | 44 × 30 | 1.1 s |
| cancelled | Escape or cancel | a cross in a muted disc | 44 × 30 | 0.7 s |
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
  views being swapped. When hidden, it grows in from the bottom edge.
  Cancelling collapses it to the compact cross. Content cross-fades in 0.14 s.
- The waveform is nine bars in an arch (centre bars taller). The level is the
  recorder's own meter, smoothed, and stretched so normal speech fills the
  pill; each bar gets repeatable per-tick noise so neighbours move against each
  other the way speech does. Silence is a row of dots, so it is obvious when
  the microphone hears nothing.
- Near-target processing uses the same segments and accessibility wording as the
  pill. It appears beside verified caret or editable-field bounds and accepts no
  input. If the target changes, is secure, or cannot be verified, use the
  ordinary pill until a reliable target is found. End near-target feedback on
  completion, failure, or cancellation.
- Processing holds three horizontal segments in a track distinct from the
  vertical waveform. Only their opacity changes, at up to 20 updates per second.
- The check draws in as its disc pops. An error gets an outline in the existing
  error colour and gives one short sideways shake.
- The panel never moves during a session. It is placed at the bottom centre of
  the screen under the pointer when a recording starts and rechecked at rest.

Reduce Motion (`PillMotion(reduceMotion: true)`): no spring and no shake, sizes
change at once with a 0.2 s cross-fade, and the listening arch stays fixed
regardless of input. The processing segments stay solid, and the check appears
whole at rest. Every state stays distinguishable without movement.

## Sound

Four cues from one family, rendered at 44.1 kHz by `ToneSynthesizer` when the
app starts. No audio file is shipped. Every note is a sine with a little second
and third harmonic, a 6 ms raised-cosine attack and an exponential decay to
silence, so it starts without a click and rings out. All four are built on D
and A, which is what makes them sound like one instrument.

| Cue | Notes | Length |
| --- | --- | --- |
| start | D5 then A5, a rising fifth | 0.12 s |
| stop | A5 then D5, the same fifth falling | 0.165 s |
| error | D4 then B♭3, low and falling | 0.29 s |
| cancel | one note gliding D5 down to A4 | 0.12 s |

Choices: start and stop are a matched pair so the ear learns them as "open" and
"closed"; error is an octave lower and slower so it cannot be mistaken for
either; cancel is a single soft slide, the least assertive of the four. Peaks
stay under 0.2 of full scale (tested) so the cues sit below system alert
volume. One setting turns all of them off and another sets their volume
(`SoundVolume`, 70% by default). The same transitions drive the trackpad
haptics; see [`design-system.md`](design-system.md).

The start cue must not end up in the transcript. It plays as recording starts,
and `RecorderCapture` drops the head of the recording that could contain it
(the cue's length plus 0.04 s for the output device, `SoundDesign.recordingLeadIn`).
With sounds off nothing is dropped. The cost is that speech in the first
0.16 s after the key goes down is not recorded while sounds are on.

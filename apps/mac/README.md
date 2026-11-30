# Reecho for macOS

The app target: views, lifecycle and system integration. Logic lives in
[`packages/ReechoCore`](../../packages/ReechoCore).

```sh
brew install xcodegen
cd apps/mac && xcodegen     # generates Reecho.xcodeproj (not committed)
open Reecho.xcodeproj
```

Runs on macOS 14 or later. Build with Xcode 26 or later to compile the
layered Icon Composer app icon.

## Hotkey permissions

The global hotkey needs Accessibility (or, to observe keys without consuming
them, Input Monitoring). The menu offers to request it when it is missing. A
locally built app is ad-hoc signed, so each rebuild changes its identity and
macOS drops the grant: switch Reecho off and on again in System Settings >
Privacy & Security > Accessibility, or run
`tccutil reset Accessibility app.reecho.mac` and grant it again.

Session transitions are logged:
`log stream --info --predicate 'subsystem == "app.reecho.mac"'`.

## Driving the interface without a microphone (debug builds)

`scripts/debug-interface.sh key=value ...` sends a local distributed
notification to a running debug build. Keys are documented in
`Reecho/Interface/InterfaceDebug.swift`.

```sh
scripts/debug-interface.sh pill=recording level=0.6     # hold the pill in a phase
scripts/debug-interface.sh pill=live                    # follow the session again
scripts/debug-interface.sh health=microphoneMissing     # show a health state; health=live to stop
scripts/debug-interface.sh onboarding=model             # open setup at a step; onboarding=reset
scripts/debug-interface.sh reduceMotion=1               # pill as with Reduce Motion on
scripts/debug-interface.sh window=main page=keys        # open the main window at a page; window=close
scripts/debug-interface.sh appearance=dark              # light, dark or system
scripts/debug-interface.sh history="Some text"          # add a transcript to the history
scripts/debug-interface.sh summary=fixture              # write a fixture summary for the selected recording
```

To run real dictations on a Mac with no microphone, start the debug build with
an audio file as the recording source. The hotkey, the level display, the
engine and insertion all run as usual; only the samples come from the file.

```sh
say -o /tmp/speech.aiff "Reecho types what I say."
open -n --env REECHO_DEBUG_AUDIO=/tmp/speech.aiff path/to/Reecho.app
```

Use a disposable Studio library with invented transcripts for `summary=fixture`.
It exercises the reader and sidecar without using Apple Intelligence.

The same audio fixture works in Studio. Open it with
`scripts/debug-interface.sh window=main page=studio`, choose **Record Memo**,
then wait for a provisional passage before choosing **Stop & Save**. With a
ready speech model, Studio paces the fixture into the live preview, then
replaces it with the final transcript of the entire fixture. Use a fixture
with several phrases and pauses to check the meter and new passages arriving.
The meter also works when live transcription is unavailable. Use a
disposable library when testing deletion or sync. The [persona run](../../testing/personas/runs/2026-11-28-studio/README.md)
describes the recovery and provider checks.

These debug hooks are compiled out of release builds.

# Studio meetings beta checks

Run the Core memo tests on macOS with `swift test --package-path packages/ReechoCore --filter MemoTests`. They exercise old manifests, saved and interrupted recordings, import, timed playback data, title conflicts, speaker classification and corrections, access scope and deletion.

## Read aloud

Run `swift test --package-path packages/ReechoCore --filter StudioSpeechQueueTests` for queue order, optional labels, the untimed fallback, and playback transitions.

In a disposable library, open an invented transcript with several timed passages and a saved summary. With networking disconnected and a system voice already installed, listen to both using **Read Aloud**. Check that a timed transcript highlights and follows the spoken passage, that **Pause** holds its position, that **Resume** continues there, and that **Stop**, switching recordings, and closing the window each end synthesis. Try **Edit → Speech → Read Studio Transcript Aloud** and **Option–Command–R**. Change the voice and rate in **General → Read Aloud**, and confirm the next session uses them without a download. With speech active, turn on VoiceOver; check that speech stops, Read Aloud is disabled, and the help points to **VO–A**.

## Caption export

Run `swift test --package-path packages/ReechoCore --filter CaptionExportTests` for exact SRT and WebVTT output, Unicode and markup fixtures, sentence splitting, two lines of dialogue per cue, lines of up to 42 visible characters, six-second cue limits, and non-overlapping millisecond intervals. A speaker label may add display lines to the first cue without changing its timing.

In Studio, select an invented recording with timed passages. Export both formats using **File → Export Captions** and the recording’s context menu. Confirm the default filename and suffix, cancel one save, and verify the audio, transcript, and timing sidecar are unchanged. Try an older recording with an untimed transcript and check for the timing explanation. When possible, play the recording with the exported captions and spot-check the first cue, a split passage, and a pause between passages.

### Captioned video export

Use a screen movie fixture with an invented transcript, a corrected speaker name, and at least one gap between cues. Use **File → Export Video with Captions…** and the recording’s context menu to save separate copies. In QuickTime, seek into a cue and then into the gap; the text should appear only at the cue, without enabling a subtitle track. Check the original movie and sidecar checksums. Cancel a longer export from the progress sheet and verify no new file replaces the chosen destination. Check the menu’s explanation on an audio recording and on a screen recording with no timings.

## Screen recording (beta)

Use a disposable **On This Mac** library on macOS 15+. Open **New Screen Recording** and cancel the macOS picker; verify there is no new entry. Repeat with screen sharing denied and check the System Settings explanation. Select one window, then one display in a separate run. Route invented synthesized speech into a virtual microphone (see the input routing check below). Stop after a few seconds, then check the movie video and microphone tracks, timed transcript, **Captions** during playback, and both caption exports. Play unrelated system audio and confirm it is not captured.

While recording, stop the share from the macOS menu and verify Studio keeps the movie. Repeat on a disposable low-space volume, then quit during capture in a separate run and reopen Studio. In each case check that the kept movie plays and an unpublished recording offers **Save & Transcribe**. Check that the movie and its enclosing package have owner-only permissions and that deleting the recording deletes the movie. If you mark a screen recording as a meeting and explicitly share it, confirm Assistant Access still returns only the transcript, not the movie, audio, or a file path. Keep the beta label until these capture and recovery checks pass on physical hardware.

## Speaker attribution holdout

The [Community-1 holdout](speaker-holdout.md) documents file-based tests for overlap, silence, brief third-speaker replies, and turns crossing chunk boundaries. The follow-up separates tuning and held-out fixtures and explains why the tested settings did not replace the shipped estimator. The DER and VM resource measurements don't replace the AMI human recordings or physical live-call checks.

### Speaker corrections

Open a timed fixture with a duplicate speaker ID and an unknown or misattributed reply. Control-click a speaker label, rename it and verify the other passages update. Merge the duplicate into the renamed speaker, then change one passage to a new speaker and name it. Use **Edit → Undo** and **Redo** for each action. Reopen the recording, copy its transcript, export both caption formats, and check a granted assistant's transcript for the corrected labels; a client without a grant must still be denied. Keep checksums of the source audio and transcript, and confirm they do not change.

## Studio capture levels

Run the generated level fixtures on a Mac without a microphone or model:

```sh
swift test --package-path packages/ReechoCore --filter 'quietMicrophone|studioLeveling|callTimeline|callSources|callLeveling|invalidMicrophone|failedMicrophone'
```

The call fixture sends overlapping 16 kHz tones in 20 ms packets. The 431 Hz
microphone signal has a 0.004 peak, and the 733 Hz app signal has a 0.12 peak.
The test measures each component in the last second, after the gain settles.
The “before” mix was also measured by running the pre-fix timeline on the
same packet sequence. The microphone-only fixture writes a 16-bit PCM CAF,
measures it before and after saving, then checks that the file format is
preserved and Studio sends every published frame to its transcription
interface in order. These are signal levels, not transcription or diarization
scores.

| Signal | Before (RMS / peak dBFS) | After (RMS / peak dBFS) |
| --- | --- | --- |
| Call microphone, overlapping | −54.71 / −51.70 | −26.89 / −23.88 |
| Selected app, overlapping | −25.17 / −22.16 | −21.43 / −18.42 |
| Saved microphone-only CAF | −50.97 / −47.96 | −26.89 / −23.88 |

An onset fixture feeds the 733 Hz tone after half a second of silence. Its
first 10 ms peak measured −18.42 dBFS both before and after leveling, in the
live microphone preview and call mix. The fast peak envelope limits gain
before the slower RMS estimate catches up. The settled levels above are
unchanged at the reported precision.

The old mixer multiplied both sources by 0.65, losing about 3.74 dB even
when only one source spoke, without changing the level difference between
them. The microphone-only path passed the recorder output through without
levelling. Neither playback nor ASR repaired those levels. The new mix
applies bounded gain to each source before addition, leaves very low
background untouched, and soft-limits the combined peaks. Microphone-only
recordings finished normally in Studio are levelled in the local draft
before publication. Imported, previously published and recovered unfinished
audio are not rewritten.

On the macOS 26.6.2 guest, Core Audio reported no default input or output
device and `afplay` failed to start (`AudioQueueStart failed (-66680)`).
The fixtures verify the deterministic loss and fix downstream of device
conversion. They cannot diagnose the reporter's physical capture levels or
verify the live ScreenCaptureKit stream; use the physical-route checks below
and [#94](https://github.com/Shreyasdbz/reecho/issues/94) for that.

## Native and assistant walkthrough

Build the Debug app and pass its executable to the protocol test:

```sh
uv run --with 'mcp>=1.20,<2' python testing/meetings/check-mcp.py /path/to/Debug/Reecho.app/Contents/MacOS/Reecho
```

It creates a temporary library with invented transcripts and separate grants for the two client configurations. The official MCP client starts the real executable over stdio, lists and fetches shared meetings, follows pagination and verifies revocation on an open connection. Only Debug builds accept the temporary grant directory override.

For the native walkthrough, use an isolated library and a recording with known speakers in A/B/A order. In Studio choose Record Memo with detection enabled. Check that the same UUID becomes a meeting, the playback highlight follows a seek, and its transcript remains excluded from assistant access. Mark it as a voice memo and verify a second analysis respects the choice. In a fresh macOS account, deny Calendar, check recording is available, then grant access, select an invented event, and verify its title before starting.

On November 28, the native Apple Silicon walkthrough used synthesized dialogue and both actual on-device models. The guest walkthrough exercised the system Calendar prompt, denial, subsequent grant and event selection. These checks exercise behavior. The measured speaker results and desktop checks follow below. The remaining hardware and accuracy checks are tracked in [#94](https://github.com/Shreyasdbz/reecho/issues/94).

## 0.4.3 verification

[Speaker detection against 0.4.2](speaker-evaluation-0.4.3.md) includes eight complete meetings, eighteen short conversations, the old regression clips and the exact reproduction steps. The MCP check above also verifies user-assigned names, numbered fallbacks, pagination and revocation. Run it against the Debug app and its bundled `Contents/MacOS/reecho-meetings` helper.

In a macOS 26.6.2 guest, the installed 0.4.2 app fetched the regular production feed and offered 0.4.3. **Install Update → Install and Relaunch** started build 10 from Applications. Its signature verified, the recording, notes and transcript retained their SHA-256 checksums, and both signed MCP entry points returned the speaker name saved in Studio. This exercised a user-initiated update. The [scheduled installation scenario](../personas/scenarios/05-software-updates.md) remains open in [#51](https://github.com/Shreyasdbz/reecho/issues/51).

## 0.4.1 verification

- In a disposable macOS 26.6.2 guest, three independent processes produced distinct tones. This test used explicit device routing for the players. A later test with separate system defaults exposed the microphone regression documented below. BlackHole delivered the microphone at 431 Hz. The selected call app and an unrelated app played 733 and 1597 Hz onto a separate virtual output. In a 19.82-second Studio recording, the median one-second amplitudes were 0.07800, 0.07800 and below 0.000001 respectively. Cancelling Apple's picker left the library untouched. Closing the selected app or changing the microphone stopped capture and kept the recording. Physical Bluetooth and USB headset changes still need a hardware pass.
- Both signed-in desktop clients found the single explicitly shared test meeting and returned the same randomly generated value stored only in its transcript. Claude Desktop 7.37095.0 used the app's stdio command. ChatGPT Desktop 26.1120.50957 used a private plugin containing a standalone helper. The bundled client also logged both MCP tool calls. The credential checks above cover the negative paths. Both test grants were revoked afterward.
- [Real conversation scores and reproduction](ami-evaluation.md) cover the production diarizer. Speaker numbers are estimates. Listen to the passage before attributing a quote.

To repeat the routing check, send independent continuous sine waves at 0.12 peak amplitude from three processes. Route 431 Hz to the virtual microphone, and send the 733 and 1597 Hz processes to a separate output. Select only the 733 Hz app in Studio. Record at least five seconds and choose **Stop & Save**. Convert the saved CAF with `afconvert -f WAVE -d LEI16@16000 recording.caf capture.wav`, then run `python3 testing/meetings/check-call-routing.py capture.wav`. The check measures the median amplitude per frequency across complete seconds after startup. Repeat with picker cancellation, microphone changes and the selected process exiting. Keep test audio in a disposable library.

## Split input and output regression

Use an isolated Mac with a virtual input such as BlackHole and a distinct default output. Set **Sound → Input** to BlackHole and **Sound → Output** to the other device. Use the same device choices across the control and the call test. Generate two invented phrases.

```sh
say -v Daniel -o local.aiff "I have packed the blue notebook. I will bring two pencils to the bridge."
say -v Samantha -o remote.aiff "The trail map is on the kitchen table. We will meet beside the bridge on Friday."
afconvert -f WAVE -d LEI16@48000 -c 1 local.aiff local.wav
afconvert -f WAVE -d LEI16@24000 -c 1 remote.aiff remote.wav
swift testing/meetings/play-on-device.swift local.wav BlackHole2ch_UID
```

1. Make a short microphone-only memo. Its transcript must contain “blue notebook”. Leave the fixture playing.
2. Open the remote WAV in Safari. In Studio choose **Record Meeting → Include audio from a call app** and share Safari. Record at least two repetitions of the microphone phrase.
3. Stop the fixture player, then play the remote phrase in Safari. Stop and save in Studio. Read the saved transcript and listen back. Both “blue notebook” and “kitchen table” must be present. Repeat the three-tone check with this device arrangement to verify unrelated app audio stays excluded.
4. For 0.4.1 (7), the control passed and the call transcript omitted the microphone phrase. The saved CAF contained digital silence throughout the microphone-only interval. The installed release had microphone permission. Repeating with a verified fixture ruled out a silent test source.

The signed and notarized 0.4.2 (9) installed from a clean account and through the Sparkle update from 0.4.1. In the updated installation, the saved transcript contained both “kitchen table” from Safari and “blue notebook” from the virtual microphone. In a separate recording, changing the default input stopped capture and preserved 8.99 seconds of audio. Measured median amplitudes were 0.05512 (microphone), 0.05076 (Safari) and 0.00001944 (unrelated player). The release passed the routing check with separate default input and output devices. A physical headset reconnect and a sustained live call on two Macs remain open in [#94](https://github.com/Shreyasdbz/reecho/issues/94).

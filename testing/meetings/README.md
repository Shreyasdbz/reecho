# Studio meetings beta checks

Run the Core memo tests on macOS with `swift test --package-path packages/ReechoCore --filter MemoTests`. They exercise old manifests, saved and interrupted recordings, import, timed playback data, title conflicts, speaker classification and corrections, access scope and deletion.

Build the Debug app and pass its executable to the protocol test:

```sh
uv run --with 'mcp>=1.20,<2' python testing/meetings/check-mcp.py /path/to/Debug/Reecho.app/Contents/MacOS/Reecho
```

It creates a temporary library with invented transcripts and separate grants for the two client configurations. The official MCP client starts the real executable over stdio, lists and fetches shared meetings, follows pagination and verifies revocation on an open connection. Only Debug builds accept the temporary grant directory override.

For the native walkthrough, use an isolated library and a recording with known speakers in A/B/A order. In Studio choose Record Memo with detection enabled. Check that the same UUID becomes a meeting, the playback highlight follows a seek, and its transcript remains excluded from assistant access. Mark it as a voice memo and verify a second analysis respects the choice. In a fresh macOS account, deny Calendar, check recording is available, then grant access, select an invented event, and verify its title before starting.

On November 28, the native Apple Silicon walkthrough used synthesized dialogue and both actual on-device models. The guest walkthrough exercised the system Calendar prompt, denial, subsequent grant and event selection. These checks exercise behavior. Real meeting accuracy, sustained long recordings and end-to-end desktop client testing are tracked in [#94](https://github.com/Shreyasdbz/reecho/issues/94).

## 0.4.1 verification

- In a disposable macOS 26.6.2 guest, three independent processes produced distinct tones. BlackHole delivered the microphone at 431 Hz. The selected call app and an unrelated app played 733 and 1597 Hz onto a separate virtual output. In a 19.82-second Studio recording, the median one-second amplitudes were 0.07800, 0.07800 and below 0.000001 respectively. Cancelling Apple's picker left the library untouched. Closing the selected app or changing the microphone stopped capture and kept the recording. Physical Bluetooth and USB headset changes still need a hardware pass.
- Both signed-in desktop clients found the single explicitly shared test meeting and returned the same randomly generated value stored only in its transcript. Claude Desktop 7.37095.0 used the app's stdio command. ChatGPT Desktop 26.1120.50957 used a private plugin containing a standalone helper. The bundled client also logged both MCP tool calls. The credential checks above cover the negative paths. Both test grants were revoked afterward.
- [Real conversation scores and reproduction](ami-evaluation.md) cover the production diarizer. Speaker numbers are estimates. Listen to the passage before attributing a quote.

To repeat the routing check, send independent continuous sine waves at 0.12 peak amplitude from three processes. Route 431 Hz to the virtual microphone, and send the 733 and 1597 Hz processes to a separate output. Select only the 733 Hz app in Studio. Record at least five seconds and choose **Stop & Save**. Convert the saved CAF with `afconvert -f WAVE -d LEI16@16000 recording.caf capture.wav`, then run `python3 testing/meetings/check-call-routing.py capture.wav`. The check measures the median amplitude per frequency across complete seconds after startup. Repeat with picker cancellation, microphone changes and the selected process exiting. Keep test audio in a disposable library.

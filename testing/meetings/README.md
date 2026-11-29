# Studio meetings beta checks

Run the Core memo tests on macOS with `swift test --package-path packages/ReechoCore --filter MemoTests`. They exercise old manifests, saved and interrupted recordings, import, timed playback data, title conflicts, speaker classification and corrections, access scope and deletion.

Build the Debug app and pass its executable to the protocol test:

```sh
uv run --with 'mcp>=1.20,<2' python testing/meetings/check-mcp.py /path/to/Debug/Reecho.app/Contents/MacOS/Reecho
```

It creates a temporary library with invented transcripts and separate grants for the two client configurations. The official MCP client starts the real executable over stdio, lists and fetches shared meetings, follows pagination and verifies revocation on an open connection. Only Debug builds accept the temporary grant directory override.

For the native walkthrough, use an isolated library and a recording with known speakers in A/B/A order. In Studio choose Record Memo with detection enabled. Check that the same UUID becomes a meeting, the playback highlight follows a seek, and its transcript remains excluded from assistant access. Mark it as a voice memo and verify a second analysis respects the choice. In a fresh macOS account, deny Calendar, check recording is available, then grant access, select an invented event, and verify its title before starting.

On November 28, the native Apple Silicon walkthrough used synthesized dialogue and both actual on-device models. The guest walkthrough exercised the system Calendar prompt, denial, subsequent grant and event selection. These checks exercise behavior. Real meeting accuracy, sustained long recordings and end-to-end desktop client testing are tracked in [#94](https://github.com/Shreyasdbz/reecho/issues/94).

# Meetings in Studio (beta)

In Studio, choose **Memo** (Shift–Command–N) to start recording a thought or **Meeting** (Option–Command–N) to set up a conversation. Both use the same library. The cards in an empty Studio become compact toolbar buttons when you have saved recordings. The recording bar shows elapsed time and the input level. Choose **Library** on the bar or switch to another section to browse without stopping. Choose **Live Transcript** on the bar to return to the preview. With your speech model ready, this preview shows new passages on your Mac; it may mishear words and is not saved or shared. **Stop & Save** (Command–Return) works from any page in the main window and keeps the audio before transcribing the full recording.

In a narrow window, the recording bar stays on one line and switches to icons. Hover over a control to see its name. If a recording needs attention, its notice appears below the current page, even if you left Studio. You can return to Studio without dismissing the notice.

From any page in the Reecho window, choose **Start Memo** or **Start Meeting…** in the **Studio** menu. **Command–K** also lists the actions and their shortcuts. A conflicting custom global shortcut takes precedence. While recording, a small vertical live indicator stays docked to the right edge of your screen across Spaces and full-screen apps (and is excluded from screenshots and shared screens via `sharingType = .none`). Click it to jump back to your note, hover to reveal **Pause** and **Stop**, or drag it vertically along the edge; turn it off anytime under **Settings › General › Studio → Show Studio recording indicator**. For a richer floating bar with elapsed time, input level, and live transcript preview, enable **Meeting overlay** in **General › Studio** (off by default); clicking **–** collapses it back to the edge indicator, and clicking the indicator restores it.

Search recordings with **Command–F**. Search checks titles and the start of downloaded transcripts and notes, and does not download files. Recording rows preview the saved summary when available, or the start of the transcript otherwise. Use the menu beside **Recordings** to sort by newest, oldest, longest, or title and filter to All, Memos, Meetings, or Has summary. Reecho remembers both choices. An untitled recording takes its date and time as its name. Open the recording’s actions to rename or delete it. Choose **Share Transcript** or **Notes & Speakers → Share Saved Notes** to send a copy through the macOS share menu. Neither action gives an assistant access to the recording.

If a new recording would be hidden by the current filter, Studio switches to **All** to show it. Otherwise it keeps the filter.

Swipe a recording to the right to **Pin** or **Unpin** it, or swipe left for **Delete** and confirm before removing it. Right-click a row to pin, rename, share its transcript, or delete it. The Delete key also asks for confirmation. For the selected recording, **Pin Recording** or **Unpin Recording** is available in the **Studio** menu and **Command–K**. Pins are saved in the library and sync with it. The **Pinned** section respects search and filters, and Studio sorts pinned and unpinned recordings separately.

## Record a conversation

Let everyone know before you record. The microphone hears people in the room. For a headphone call on macOS 15 or later, turn on **Include audio from a call app**, then choose **Choose App & Record…**. In the macOS picker select the app playing the call. Studio saves its audio together with your selected microphone. A browser can play sound from several tabs, so pause other tabs in that browser first.

Studio automatically adjusts levels for new microphone recordings and adjusts call app audio separately before mixing. If you are hard to hear, check the selected input in macOS Sound settings and move closer to the microphone.

If you already have a recording, choose **Import Audio…** in Studio, select the file, then choose **Import & Transcribe**. Studio copies the audio into the selected library and leaves the source file and audio levels unchanged. Imports started this way aren’t shared with authorized assistants unless you choose **Include in Assistant Access** in the recording’s actions. Find the recording in Studio to read its transcript and play its audio. No summary model is required; if there’s no saved summary, the transcript comes first.

Choose **Use Calendar** to pick a title from upcoming events on this Mac. You can skip Calendar or disconnect it in the event menu. Only the title you choose is copied into the recording.

## Record your screen (beta)

On macOS 15 or later, choose **New Screen Recording** in Studio and pick a display or window in the macOS sharing picker. Reecho records what you pick and your microphone. It does not record system audio or camera video. Let people know before you record and close anything you don’t want to share.

Choose the **On This Mac** library before you start. If macOS blocks sharing, allow Reecho in **System Settings → Privacy & Security → Screen & System Audio Recording**, then try again. While recording, the usual Studio indicator and **Stop & Save** are available. Screen recordings don’t pause or show a live transcript.

Stop to save and transcribe the video on your Mac. If the share ends or space runs low, Studio stops saving new footage and keeps what it recorded. If you quit while recording, reopen Studio and choose **Save & Transcribe** on the recovered recording. You can play a recovered video before transcribing it. Delete removes the video and transcript from this Mac.

Play the video in its detail view and use **Captions** to show or hide timed text. You can export a separate video with permanent captions or separate SRT and WebVTT files. Assistant Access never includes the video or its audio; only the transcript can be shared through the existing meeting access controls.

## Summarize a recording

When an on-device model is ready, Studio creates a generated **Summary** after Stop & Save and transcription. For an older recording, choose **Generate Summary** in its reader, including to replace a 0.5.0 excerpt-based summary. The model describes the recording in its own words in one paragraph, including explicit decisions or next steps when present. Short recordings may show “Not enough to summarise.” Check the transcript to verify details.

The **Summary actions** menu lets you hide, regenerate or delete the summary without changing the audio, transcript or notes. To stop generating summaries automatically, turn off **Automatic summaries** in **General**. You can still generate one on demand when a local model is available.

Studio prefers Apple Intelligence on macOS 26 or later. If it is not ready on an Apple silicon Mac, open **Models → Studio Summaries** and choose **Download Summary Model** (1.12 GB), or enable Apple Intelligence in System Settings if supported. You can cancel and resume the download or delete the model from the same page. Reecho never downloads a summary model automatically, and inference runs on your Mac.

## Read aloud

Choose **Read Aloud** under the transcript or saved summary to hear its text, not the original audio. Use **Pause**, **Resume**, or **Stop** in the reader or under **Edit → Speech**. Press **Option–Command–R** to read the transcript if that shortcut doesn't conflict with a global shortcut. Studio highlights and scrolls to the passage it is reading when the playback timings match the saved transcript. Switching recordings or closing the window stops speech.

In **General → Read Aloud**, choose an installed macOS voice and speaking rate. **System Voice** and **Normal** are the defaults. Turn on **Read speaker names** to include the transcript’s speaker labels, including corrections. Studio uses on-device synthesis, does not download voices, and does not support Personal Voice.

VoiceOver takes priority: turning it on stops Studio speech, and **Read Aloud** is disabled while it is on. Use VoiceOver’s **Read All** command (**VO–A**) to read the accessible text instead.

## Find a speaker or a passage

**Find speakers after transcription** estimates who spoke when. The first check downloads the speaker models if they aren't ready. The analysis runs on your Mac. Numbers identify voices within one recording. Select a turn under **Notes & Speakers → Speaker estimates** to seek to it. Play or scrub to follow the highlighted passage. For older recordings choose **Generate Playback Timings** to keep the original transcript and add timed passages.

In a timed meeting transcript, click or Control-click a speaker label:

- **Rename Speaker…** changes the label everywhere in this recording. Clear the name to restore the number.
- **Merge into…** combines duplicate speaker IDs and keeps the destination label.
- **Change Speaker** assigns just this passage to another speaker. Choose **New Speaker** when the voice has no label yet, then rename it. Use this on an **Unknown Speaker** passage or to correct a mistaken estimate.

Merge and reassignment save immediately. A rename saves when you choose **Save**. Use **Edit → Undo** (Command–Z) to reverse the last correction made in the transcript. No speaker check runs, and the original audio and transcript text do not change. Corrected labels appear in transcript copies, caption exports, and the transcript assistants can read when you have already allowed access. You can also rename from **Notes & Speakers → Speaker estimates**.

To replace an existing estimate, choose **Notes & Speakers → Speaker estimates → Recheck Speakers**. Rechecking replaces speaker turns and passage assignments. The previous result stays available until the new pass finishes. A name carries over when exactly the same turns still identify one speaker. Studio asks before replacing an existing result. You can check an existing memo under **Notes & Speakers** or turn on **Library Options → Detect Speakers in New Memos**. Two detected voices can turn a memo into a meeting. It keeps its title, recording, notes and transcript. Choose **Mark as Voice Memo** to correct a mistaken estimate. Reecho remembers that choice.

## Export captions

Select a recording in Studio and choose **File → Export Captions**, or Control-click the recording and choose **Export Captions**. Choose **SubRip (.srt)** or **WebVTT (.vtt)**, then pick where to save the file. The export is a separate UTF-8 file. It doesn’t change the recording, transcript, notes, or Assistant Access settings.

If an export command is unavailable, hover over it in the File menu or read the help in the recording’s context menu. For a recording with no transcript, choose **Transcribe Recording**. For an untimed transcript, choose **Generate Playback Timings** below the transcript to enable SRT, WebVTT, and (for screen recordings) captioned video export. Captions use the timing of existing transcript passages. When a passage is split for readability, cue times within it are estimates rather than word-level alignment. SRT and WebVTT export text only.

To make a video with permanent captions, select a saved screen recording with playback timings and choose **File → Export Video with Captions…**, or Control-click its row and choose the same command. Pick a location for the `.mp4` or `.mov` copy. The export runs locally, includes corrected speaker names, and leaves the original untouched. Choose **Cancel** in the progress sheet to stop without saving the copy.

## Give an assistant access

In **Library Options → Assistant Access**, pick a desktop client and choose **Allow & Copy Configuration**. The configuration contains a secret for the selected library. Keep it on your Mac. A client can read meeting titles, dates and shared transcripts. Its provider may receive the returned text. Private notes and audio stay in the library.

Recordings started with **Meeting** are included once you authorize a client. A meeting detected from a memo, or marked by hand, requires **Include in Assistant Access** in its recording menu. Turn that option off to exclude one recording. **Revoke Access** stops future reads by that client. Replacing the key invalidates its previous configuration.

- **Claude Desktop**. Merge the copied server entry into the existing `mcpServers` object in Claude Desktop’s developer configuration. Restart Claude. [Claude local MCP setup](https://modelcontextprotocol.io/docs/develop/connect-local-servers)
- **ChatGPT Desktop**. Create a private local plugin using the [desktop plugin instructions](https://developers.openai.com/plugins/build/plugins). In Assistant Access choose **Show Plugin Helper in Finder**. Copy the signed `reecho-meetings` executable into the plugin folder and save the copied configuration beside it as `mcp.json`. Refresh the helper when Reecho updates. Register the plugin in your personal marketplace, restart the desktop app and enable it in a local thread. The manifest and marketplace example below contain no credentials.

Example root `plugin.json`:

```json
{
  "$schema": "https://agent-plugins.org/schemas/1.0.0/plugin.schema.json",
  "name": "reecho-meetings",
  "version": "0.1.0",
  "description": "Read meeting transcripts you shared from Reecho Studio."
}
```

For a private marketplace used only by this account, create the following layout in a local folder you own. Keep its permissions at `0700` and `mcp.json` at `0600`.

```text
Reecho Plugins/
  .agents/plugins/marketplace.json
  plugins/reecho-meetings/
    plugin.json
    mcp.json
    reecho-meetings
```

Save this as the marketplace manifest.

```json
{
  "name": "reecho-local",
  "interface": { "displayName": "Reecho" },
  "plugins": [{
    "name": "reecho-meetings",
    "source": { "source": "local", "path": "./plugins/reecho-meetings" },
    "policy": { "installation": "AVAILABLE", "authentication": "ON_INSTALL" },
    "category": "Productivity"
  }]
}
```

From that marketplace directory, register and install it with the client bundled in ChatGPT Desktop. Then open a fresh local chat and select the plugin. A plugin installed before replacing a key or helper needs to be reinstalled to refresh its local copy.

```sh
client="/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"
"$client" plugin marketplace add "$PWD"
"$client" plugin add reecho-meetings@reecho-local
```

Try asking your assistant, “Which meetings have I shared from Studio?” It can search titles and fetch one transcript at a time. See the [tested desktop client versions and capture checks](../../testing/meetings/README.md).

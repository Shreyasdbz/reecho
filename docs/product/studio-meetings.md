# Meetings in Studio (beta)

In Studio, choose **Record Memo** for a thought or **Record Meeting** for a conversation. Both use the same library. **Stop & Save** keeps the audio before transcription starts. An untitled recording takes its date and time as its name. Open the recording’s actions to rename or delete it.

## Record a conversation

Let everyone know before you record. The microphone hears people in the room. For a call taken through headphones, use **Record Meeting → Import Audio** with a recording of the call. Studio copies the audio into the selected library and leaves the source file in place.

Choose **Use Calendar** to pick a title from upcoming events on this Mac. You can skip Calendar or disconnect it in the event menu. Only the title you choose is copied into the recording.

## Find a speaker or a passage

**Find speakers after transcription** estimates who spoke when. Its first use downloads two small models. The analysis runs on your Mac. Numbers identify voices within one recording. Select a turn under **Notes & Speakers → Speaker estimates** to seek to it. Play or scrub to follow the highlighted passage. For older recordings choose **Generate Playback Timings** to keep the original transcript and add timed passages.

You can check an existing memo under **Notes & Speakers** or turn on **Library Options → Detect Speakers in New Memos**. Two detected voices can turn a memo into a meeting. It keeps its title, recording, notes and transcript. Choose **Mark as Voice Memo** to correct a mistaken estimate. Reecho remembers that choice.

## Give an assistant access

In **Library Options → Assistant Access**, pick a desktop client and choose **Allow & Copy Configuration**. The configuration contains a secret for the selected library. Keep it on your Mac. A client can read meeting titles, dates and shared transcripts. Its provider may receive the returned text. Private notes and audio stay in the library.

Recordings started with **Record Meeting** are included once you authorize a client. A meeting detected from a memo, or marked by hand, requires **Include in Assistant Access** in its recording menu. Turn that option off to exclude one recording. **Revoke Access** stops future reads by that client. Replacing the key invalidates its previous configuration.

- **Claude Desktop**. Merge the copied server entry into the existing `mcpServers` object in Claude Desktop’s developer configuration. Restart Claude. [Claude local MCP setup](https://modelcontextprotocol.io/docs/develop/connect-local-servers)
- **ChatGPT Desktop**. Create a private local plugin using the [desktop plugin instructions](https://developers.openai.com/plugins/build/plugins). Use the copied configuration as the plugin’s root `mcp.json`. Register the plugin in your personal marketplace, restart the desktop app and enable it in a local thread. The manifest and marketplace example below contain no credentials.

Example root `plugin.json`:

```json
{
  "$schema": "https://agent-plugins.org/schemas/1.0.0/plugin.schema.json",
  "name": "reecho-meetings",
  "version": "0.1.0",
  "description": "Read meeting transcripts you shared from Reecho Studio."
}
```

If you install this folder at `~/.codex/plugins/reecho-meetings`, add the following entry to the `plugins` array in `~/.agents/plugins/marketplace.json`:

```json
{
  "name": "reecho-meetings",
  "source": { "source": "local", "path": "./.codex/plugins/reecho-meetings" },
  "policy": { "installation": "AVAILABLE", "authentication": "ON_INSTALL" },
  "category": "Productivity"
}
```

Try asking your assistant, “Which meetings have I shared from Studio?” It can search titles and fetch one transcript at a time. Desktop client walkthroughs, real conversation evaluation and live call capture are tracked in [the beta exit checks](https://github.com/Shreyasdbz/reecho/issues/94).

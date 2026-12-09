# Privacy

Reecho turns speech into text on your Mac. Reecho has no accounts or analytics. This page describes local storage,
voice memo libraries, speech model downloads, and software updates. It describes what the code does; if you find a
difference, please use the
[private security reporting channel](../SECURITY.md) for possible data exposure.

## What stays on your Mac

| What | Where | How long |
| --- | --- | --- |
| Transcripts: the text of each dictation, when it was made, whether it was inserted (and if not, why), and the bundle identifier of the app it was meant for | `~/Library/Application Support/Reecho/History/history.sqlite` | As long as the History page says: 30 days by default; you can choose 1, 7 or 90 days, forever, or nothing. With nothing, a transcript is removed once it is inserted; one that could not be inserted is kept until it is pasted, deleted or replaced by the next dictation, so it is not lost. You can delete single entries or everything there. |
| Settings: your choices in the app and how far setup got | The app's preferences (`UserDefaults`, domain `app.reecho.mac`) | Until you change them or remove the app's preferences |
| The speech model | `~/Library/Application Support/Reecho/Models` | Until you delete the folder |
| Optional Studio summary model | `~/Library/Application Support/Reecho/Models` | Until you delete it in Models |

Your personal dictionary is a separate database in Application Support/Reecho/Dictionary.
Studio stores an audio file and a transcript for each memo you explicitly record.
The default library is Application Support/Reecho/Library. Reecho first records
into Application Support/Reecho/Studio Drafts so that a failed transcription
or a disconnected library does not lose the recording. Delete a memo from
Studio to remove it from the open library. A library you previously used stays
in its original folder when you switch.

Reecho restricts the default Studio library to your macOS user (directories
`0700`, files `0600`) and updates existing default-library permissions on
launch. It does not change permissions on iCloud Drive or custom libraries.

## What is never stored

- **Ordinary dictation audio.** Reecho transcribes it in memory and discards it. Studio recordings are saved when you explicitly start a voice memo.
- **Usage data.** Reecho sends no telemetry, analytics, system profile, or crash reports.

## What leaves your Mac

Speech recognition runs locally. If you choose iCloud Drive for your Studio
library, macOS syncs saved memos and transcripts through your Apple Account.
A custom folder can also be managed by a sync provider or a shared drive.
People with access to that folder can read its contents. Normal transcript
history and speech-model weights are kept outside the synced library.

If you also enable dictionary sync for that library, Reecho copies dictionary
entries to it and exchanges edits and deletions. Each Mac keeps a local
working copy under Application Support/Reecho/Dictionary Libraries. Turning
off sharing switches back to the original local dictionary. Copies already
synced are still in the library and on the other devices that opened it.

Reecho downloads the speech model files from `huggingface.co` (which redirects to its file servers) during setup, when you request another model in Models, or when files need repair. Each file is checked against a
SHA-256 checksum pinned in the source code. The request carries nothing about
you or your dictations; like any download, the server sees your IP address.

Software update checks connect to the [Reecho release website](https://reechovoice.com/) when you select
Check Now or enable a schedule. The website receives standard connection
data, such as your IP address and the updater’s HTTP user agent. Update
requests do not carry audio, transcripts, dictionary entries, or a system
profile. Automatic checks and installation are off by default.

Links on the Privacy and About pages open in your web browser.

## Studio summaries

Studio can generate a short paraphrase of a transcript using Apple's on-device model when ready. On Apple silicon, if Apple's model isn't ready, you can explicitly download the verified Qwen fallback from `huggingface.co` and its file servers. The download carries no transcript data and never starts automatically. Both models run on the Mac without sending transcript text to a server. Turn off **Automatic summaries** in **General** to stop summarizing new recordings automatically. Saved summaries can appear as recording subtitles. They are stored separately alongside the recording and sync if your chosen library syncs. Deleting a summary keeps the recording, transcript and notes. Studio does not make summaries available to authorized assistants.

## Studio meetings beta

A meeting uses the same Studio folder as a memo. Its audio, transcript, notes and optional speaker numbers, names you enter and timestamps follow the storage location you selected. Speaker detection downloads verified model files on first use and runs locally. Reecho saves no voiceprints. Calendar access is optional. Selecting an event copies its title.

Assistant access starts off. Grant a client access in Studio to let it list meeting titles and read shared transcripts and the speaker names you add. A memo classified as a meeting stays excluded until you share it. The client may send returned text to its provider. Revoke access in Studio to stop future reads. [Meeting sharing controls](product/studio-meetings.md)

## Permissions

- **Calendar** (optional in the beta): choose an upcoming event to title your meeting. Reecho reads events and never changes them.

- **Call app audio** (optional, macOS 15 or later): choose an app in the system sharing picker. Studio combines its sound with the selected microphone. All audible tabs in a selected browser can be included. Reecho saves audio only.
- **Microphone**: to hear a dictation, voice memo or microphone test that you start.
- **Accessibility**: to notice the dictation key in any app and to type or
  paste the text where your cursor is. When Reecho pastes successfully, it
  restores the previous clipboard unless something else changed it. If pasting
  fails, Reecho may leave the dictation on the clipboard so you can paste it
  yourself.
- **Login item** (optional): to start at login.

## Changes

This page changes in the same commit as the behaviour it describes. Its
history is in the
[repository](https://github.com/Shreyasdbz/reecho/commits/main/docs/PRIVACY.md).

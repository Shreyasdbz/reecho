# Privacy

Reecho turns speech into text on your Mac. Reecho has no accounts or analytics. This page describes local storage,
speech model downloads, and software updates. It describes what the code does; if you find a
difference, please use the
[private security reporting channel](../SECURITY.md) for possible data exposure.

## What stays on your Mac

| What | Where | How long |
| --- | --- | --- |
| Transcripts: the text of each dictation, when it was made, whether it was inserted (and if not, why), and the bundle identifier of the app it was meant for | `~/Library/Application Support/Reecho/History/history.sqlite` | As long as the History page says: 30 days by default; you can choose 1, 7 or 90 days, forever, or nothing. With nothing, a transcript is removed once it is inserted; one that could not be inserted is kept until it is pasted, deleted or replaced by the next dictation, so it is not lost. You can delete single entries or everything there. |
| Settings: your choices in the app and how far setup got | The app's preferences (`UserDefaults`, domain `app.reecho.mac`) | Until you change them or remove the app's preferences |
| The speech model | `~/Library/Application Support/Reecho/Models` | Until you delete the folder |

Deleting those two folders and the preferences removes everything Reecho has
written.

## What is never stored

- **Audio.** Your voice is recorded only while you dictate, held in memory
  while it is transcribed, and discarded. It is not written to disk.
- **Usage data.** Reecho sends no telemetry, analytics, system profile, or crash reports.

## What leaves your Mac

Nothing you say or dictate.

Reecho downloads the speech model files from `huggingface.co` (which redirects to its file servers) during setup, and
again only if a file is missing or damaged. Each file is checked against a
SHA-256 checksum pinned in the source code. The request carries nothing about
you or your dictations; like any download, the server sees your IP address.

Software update checks connect to the Reecho release website when you select
Check Now or enable a schedule. The website receives standard connection
data, such as your IP address and the updater’s HTTP user agent. Update
requests do not carry audio, transcripts, dictionary entries, or a system
profile. Automatic checks and installation are off by default.

Links on the Privacy and About pages open in your web browser.

## Permissions

- **Microphone**: to hear what you dictate, only while a dictation is running.
- **Accessibility**: to notice the dictation key in any app and to type or
  paste the text where your cursor is. When the text is pasted, Reecho puts it
  on the clipboard and afterwards restores what was there.
- **Login item** (optional): to start at login.

## Changes

This page changes in the same commit as the behaviour it describes. Its
history is in the
[repository](https://github.com/Shreyasdbz/reecho/commits/main/docs/PRIVACY.md).

# Scenario 1: first launch to first dictation

Persona: [Maya](../personas.md#maya-first-time-non-technical). She uses only
what the app shows her.

## Starting state

```sh
tccutil reset Microphone app.reecho.mac
tccutil reset Accessibility app.reecho.mac
tccutil reset ListenEvent app.reecho.mac
rm -rf ~/Library/Application\ Support/Reecho     # no model, no history
```

Network available. TextEdit open with an empty document.

## Steps

1. Launch Reecho.
2. Follow whatever the app presents until it says it is ready. Allow every
   permission it asks for. Do nothing the app did not ask for.
3. When the app offers a hotkey test, do it. Finish setup and check that the
   main window comes forward with the Quick Guide tour. Try Continue, Back,
   and Done. Repeat with Skip Practice followed by Skip Tour. Switch to Keys, Dictionary, and History
   and back. Compare the position of the first sidebar label and the title
   bar controls across pages. Reopen the guide from the toolbar.
4. Click into the TextEdit document. Hold the dictation hotkey the app named.
   **Say** "The birch canoe slid on the smooth planks." (corpus:
   `osr-us-000-0010-8k`, first sentence). Release.
5. Hold the hotkey for about a second without saying anything. Release.
6. Quit and launch Reecho again.

## Criteria

| ID | Criterion |
| --- | --- |
| 1.1 | On first launch an onboarding window opens by itself, without the user finding a menu bar icon first. |
| 1.2 | Each permission (microphone, accessibility) is asked for on its own step that says in one or two plain sentences why it is needed, before the system prompt appears. |
| 1.3 | Onboarding shows the model download with progress, and says it is the only thing downloaded and that audio stays on the Mac. |
| 1.4 | **must** Onboarding cannot be finished in a state where dictation cannot work: with a permission missing or the model absent it says what is missing. |
| 1.5 | The hotkey test names the key, shows the recording indicator, and confirms verified delivery without covering the inserted text. With Reduce Motion, the success check is static. With an existing transcript, reopen setup and try Paste Last in the practice editor: the words may appear, but setup must still show Skip Practice. |
| 1.6 | From launch to "ready" takes no step that needs knowledge from outside the app (no terminal, no documentation). Record the wall-clock time and the download time separately. |
| 1.7 | While the hotkey is held, a recording indicator is visible and moves with the voice; a start sound plays. |
| 1.8 | **must** After release, the sentence appears in TextEdit at the cursor. Record the text exactly and the time from release to text. |
| 1.9 | The inserted text is "The birch canoe slid on the smooth planks." with capital and full stop; at most one word differs. |
| 1.10 | **must** Step 5 inserts nothing and shows no error that would alarm the user. |
| 1.11 | **must** On relaunch, onboarding does not run again, the app is ready without a new download, and the hotkey works. |
| 1.12 | The menu bar menu shows the app is ready and how to dictate. |
| 1.13 | Open Reecho and Skip Practice both activate the main window without using the menu bar. The tour opens on its first step; Skip Tour or Escape lands on Quick Guide, where the practice field, example sentence, and current shortcut are visible. |
| 1.14 | The title bar controls and sidebar rows stay in place across Keys, Dictionary, and History. The toolbar can reopen Quick Guide. |

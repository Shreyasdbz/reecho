# Scenario 3: a permission was denied, then lost

Persona: [Sam](../personas.md#sam-denied-a-permission).

## Starting state

```sh
tccutil reset Microphone app.reecho.mac
tccutil reset Accessibility app.reecho.mac
tccutil reset ListenEvent app.reecho.mac
```

Model installed. TextEdit open with an empty document.

## Steps

1. Launch Reecho. When macOS asks for the microphone, click **Don't Allow**.
   Dismiss any Accessibility request without granting it.
2. Try to dictate with the hotkey into TextEdit.
3. Open the menu bar menu and read what it says.
4. Use only what the app offers to fix the microphone permission, grant it in
   System Settings, and come back. Do not restart the app unless it asks.
5. Do the same for Accessibility.
6. Dictate "Four hours of steady work faced us." (corpus:
   `osr-us-000-0010-8k`, ninth sentence) into TextEdit.
7. With Reecho running, switch Accessibility off for Reecho in System
   Settings. Try to dictate again.
8. Switch it back on and dictate once more.

## Criteria

| ID | Criterion |
| --- | --- |
| 3.1 | **must** After the denial the app does not look ready: within the first attempt to dictate the user is told the microphone is not allowed, in words, not only by nothing happening. |
| 3.2 | The message is where the user is looking (the recording indicator or onboarding), and the menu repeats it. |
| 3.3 | One click from the message opens the correct pane of System Settings (Privacy & Security > Microphone). |
| 3.4 | The same holds for Accessibility: named, explained, one click to the pane. |
| 3.5 | **must** After granting, the app notices without being relaunched, or says plainly that a relaunch is needed and offers it. |
| 3.6 | **must** Step 6 inserts the sentence in TextEdit. |
| 3.7 | **must** Step 7: losing Accessibility while running is shown (health surface) on the next attempt at the latest; if a dictation was transcribed, its text is kept and reachable, not dropped. |
| 3.8 | Step 8 works without relaunching. |
| 3.9 | An error sound, distinct from start and stop, accompanies the failed attempts. |
| 3.10 | At no point does the app crash, hang, or leave the recording indicator on screen. |

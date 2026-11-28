# Scenario 2 follow-up

| Criterion | Score | Evidence |
| --- | --- | --- |
| 2.1 | blocked | Opened Keys, recorded Control-Shift-J, saved with Return, and saw the new shortcut immediately in Keys. After granting Accessibility, the UI driver’s targeted keystroke did not start a global dictation in TextEdit. |
| 2.2–2.10 | not run | Outside the shortcut assignment check for this issue. |

Additional checks in the native app:

- A alone displayed “Press a key with Command, Option, or Control.” Save stayed disabled.
- The existing Paste Last Transcript shortcut displayed “Choose a different shortcut or change Paste Last Transcript first.” Save stayed disabled.
- Recorded Option-Shift-K for Paste Last Transcript, saved, and saw that binding in Keys. Turn Off changed the row to Off.
- Escape dismissed the recorder and retained the prior assignment. Restore Defaults returned both fields to `fn` or Control-Option and Control-Command-V.
- The UI driver cannot send a standalone modifier. ReechoCore covered modifier-only capture, right-hand matching and double-press lock.

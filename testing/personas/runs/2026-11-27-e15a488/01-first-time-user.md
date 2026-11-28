# Run: scenario 1, first-time user

Steps run: 1 (launch). Steps 2 to 6 could not be run: there is no onboarding
to follow, and no microphone.

Observed at launch, permissions reset: no window opens. A warning triangle
appears in the menu bar and macOS at once shows its microphone prompt:
"Reecho" would like to access the Microphone. "Reecho records your voice
while you hold the dictation key and transcribes it on this Mac."
([screenshot](01-launch-mic-prompt.jpg))

| ID | Score | Evidence |
| --- | --- | --- |
| 1.1 | not built | No window at launch; only the menu bar item. Issue #11. |
| 1.2 | not built | The system microphone prompt appears at launch with the usage sentence above, not on a step of its own. Accessibility is asked only from the menu. Issue #11. |
| 1.3 | not built | No onboarding. The download itself was not observed: the model was already installed. Issue #11. |
| 1.4 | not built | Issue #11. |
| 1.5 | not built | Issue #11. |
| 1.6 | not built | Without onboarding the user has to find the menu bar item and the "Allow Input Monitoring and Accessibility…" entry unprompted. Issue #11. |
| 1.7 | blocked | No microphone. (The pill and sounds are also not built.) |
| 1.8 | blocked | No microphone. |
| 1.9 | blocked | No microphone. |
| 1.10 | blocked | No microphone, hotkey not granted. The file-driven suite covers the pipeline half: no text on any no-speech recording in `packages/ReechoEvals/Reports/tier0-baseline.md`. |
| 1.11 | blocked | Not exercised: needs permissions granted and a microphone. |
| 1.12 | blocked | The ready state was not reached. In the not-ready state the menu's first line is "Hotkey unavailable: permission needed" ([screenshot](03-menu-after-mic-denied.jpg)). |

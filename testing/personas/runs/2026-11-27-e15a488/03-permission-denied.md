# Run: scenario 3, permission denied

Steps run: 1, 3, and a substitute for 2 and 7. Because there is no microphone
and the hotkey was not granted, "try to dictate" was replaced by the menu's
"Debug: Insert Sample Text in 3 s > Plain sentence" with the cursor in an
empty TextEdit document, which sends a fixed transcript through the same
insertion path. Steps 4 to 6 and 8 (granting in System Settings) were not run.

Observed:

- Step 1: clicked **Don't Allow** on the microphone prompt
  ([screenshot](01-launch-mic-prompt.jpg)).
- Step 3: the menu reads "Hotkey unavailable: permission needed", "Allow
  Input Monitoring and Accessibility…", "Test Microphone", "History…",
  "Dictation Language", "Debug: Insert Sample Text in 3 s", "Quit Reecho"
  ([screenshot](03-menu-after-mic-denied.jpg)). Nothing mentions the
  microphone.
- "Test Microphone" then shows "No microphone found"
  ([screenshot](03-test-microphone-result.jpg)). This machine has no input
  device, so this run cannot tell whether a denied microphone gets a message
  of its own.
- "Allow Input Monitoring and Accessibility…" opens the macOS dialog
  "Reecho would like to control this computer using accessibility features"
  with **Open System Settings** and **Deny**
  ([screenshot](03-accessibility-prompt.jpg)). Clicked **Deny**.
- Debug insert without Accessibility: TextEdit stayed empty. The log has
  `refused (accessibilityPermissionMissing) in com.apple.TextEdit` and
  `Not inserted: Accessibility permission is missing` ([`app.log`](app.log)).
  The menu then offers "Paste Last Transcript" and "Copy Last Transcript"
  ([screenshot](03-insert-without-accessibility.jpg)). Nothing appeared on
  screen at the moment of the failure.

| ID | Score | Evidence |
| --- | --- | --- |
| 3.1 | blocked | A dictation could not be attempted (no microphone, hotkey not granted). |
| 3.2 | fail | After the denial the menu does not mention the microphone at all; see step 3 above. |
| 3.3 | not built | There is no microphone message to click. Issue #11. |
| 3.4 | fail | Accessibility is named in the menu and the system dialog is one click away, with System Settings a second click; the app gives no reason why it is needed before the system dialog. |
| 3.5 | blocked | Granting was not exercised. |
| 3.6 | blocked | No microphone. |
| 3.7 | not built | The health surface is issue #11: the failure was visible only in the log. The half about the text held: the transcript was kept and offered as "Paste Last Transcript" and "Copy Last Transcript". |
| 3.8 | blocked | Granting was not exercised. |
| 3.9 | not built | Sounds are issue #11; sound output was also not observed on this machine. |
| 3.10 | pass | Through every step above the app stayed running and responsive (`pgrep` showed the process after the last step) and left nothing on screen. |

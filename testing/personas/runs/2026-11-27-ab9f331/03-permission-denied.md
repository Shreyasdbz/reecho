# Run: scenario 3, permission denied

Run as part of the same session as scenario 1, not from the scripted starting
state: Accessibility was first requested and granted in setup (steps 5 and 6),
the microphone prompt was denied at the second launch (step 1), and
Accessibility was then taken away while the app ran (step 7) with
`tccutil reset Accessibility app.reecho.mac` rather than with the switch in
System Settings. Step 8 was not run.

Observed:

- Setup, Accessibility step: "Allow Accessibility. This lets Reecho see the
  dictation key in any app and type the text where your cursor is."
  ([screenshot](03-accessibility.jpg)). "Allow Accessibility…" raised the
  macOS dialog ([screenshot](03b-accessibility-system-dialog.jpg)); "Open
  System Settings" opened Privacy & Security > Accessibility with Reecho
  listed ([screenshot](03c-settings-accessibility-pane.jpg)). After switching
  it on, the setup step read "Accessibility allowed" with no relaunch
  ([screenshot](03d-accessibility-allowed.jpg)); `app.log` 18:34:48 `hotkey
  permission: granted`.
- Microphone: at the second launch macOS asked for the microphone
  ([screenshot](12-relaunch-mic-prompt.jpg)); clicked **Don't Allow**. The
  menu still read "Ready: hold fn or ⌃⌥ to dictate"
  ([screenshot](13-menu-after-mic-denied.jpg)) and dictation went on working,
  because the debug file stands in for the microphone.
- Accessibility revoked while running (about 18:39): two clicks on Reecho's
  menu bar icon opened no menu and a click on Terminal's title bar did not
  bring Terminal forward ([screenshot](16-input-blocked-after-revoke.jpg)).
  Reecho was not hung: its main thread was waiting in the run loop
  ([`sample-after-revoke.txt`](sample-after-revoke.txt)) at 0% CPU, and
  `app.log` has no line after the revocation. After `pkill -x Reecho` the same
  click on Terminal's title bar worked at once
  ([screenshot](17-input-restored-after-quit.jpg)). Seen once; keyboard input
  during that time was not tested.
- Launched again without Accessibility: no setup window; the pill showed
  "Accessibility access needed" with an "Allow" button and the menu bar icon
  became a warning triangle ([screenshot](18-relaunch-health-pill.jpg)). The
  menu read "Accessibility access needed", "Without it Reecho cannot see the
  dictation key or type into other apps.", "Allow Accessibility…"
  ([screenshot](19-menu-health.jpg)).

| ID | Score | Evidence |
| --- | --- | --- |
| 3.1 | blocked | With the debug file source a denied microphone changes nothing; needs a real microphone. |
| 3.2 | blocked | As 3.1 for the microphone. For Accessibility the message is on the pill and repeated in the menu (last item above). |
| 3.3 | blocked | As 3.1. |
| 3.4 | pass | Named and explained in setup, on the pill and in the menu; one click to the system dialog, a second to the pane (first and last items above). |
| 3.5 | pass | Setup noticed the grant without a relaunch (first item above). |
| 3.6 | pass | With permissions granted the dictation was inserted in TextEdit (scenario 1, 1.8); the sentence was the corpus file's, not the script's. |
| 3.7 | fail | Losing Accessibility while running was not shown, and mouse clicks stopped working until Reecho was quit (third item above). On the next launch the health surface was correct. No dictation was in progress, so the "text is kept" half was not exercised. |
| 3.8 | not run | Not attempted after the finding in 3.7. |
| 3.9 | blocked | Sound was not observed. |
| 3.10 | not run | The app did not crash or leave the pill on screen in this run, but the state in 3.7 is worse than a hang for the user; scored there. |

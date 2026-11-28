# Run: scenario 1, first-time user

Starting state as scripted (permissions reset, `~/Library/Application
Support/Reecho` moved away so the model had to be downloaded). All steps run;
step 4 used `clean-2961-960-0001.wav` in place of the spoken sentence and
step 5 used `nospeech-silence.wav`, which needed a relaunch.

| ID | Score | Evidence |
| --- | --- | --- |
| 1.1 | pass | A setup window opened at launch: "Welcome to Reecho. Hold a key, speak, and your words are typed where the cursor is. Everything runs on this Mac: no account, and no audio or text ever leaves it." ([screenshot](01-welcome.jpg)). |
| 1.2 | fail | Accessibility has its own step with the reason ("This lets Reecho see the dictation key in any app and type the text where your cursor is.") before the system dialog ([step](03-accessibility.jpg), [dialog](03b-accessibility-system-dialog.jpg)). The microphone step gives its reason too, but showed "Microphone allowed" at once with no system prompt ([screenshot](02-microphone.jpg)); the macOS microphone prompt then appeared at the second launch with no setup window open ([screenshot](12-relaunch-mic-prompt.jpg)). Seen with the debug file source; not established for a real microphone. |
| 1.3 | pass | "The speech model runs on this Mac. It is downloaded once (about 483 MB) and checked before use. This is the only time Reecho uses the network.", a progress bar and "Downloading speech model: 293 of 483 MB" ([screenshot](04-model-download.jpg)); then "Speech model ready" ([screenshot](04b-model-ready.jpg)). That audio stays on the Mac is said on the first step. |
| 1.4 | pass | The Accessibility step offered only "Back" and "Allow Accessibility…" until the permission was on; the model step's button was disabled ("Downloading…") until the model was ready. Skipping the last step ("Skip for Now") is possible but only after both. Not checked: the microphone, see 1.2. |
| 1.5 | pass | "Click in the box, then hold fn or ⌃⌥ and say a sentence." ([screenshot](05-try-it.jpg)); while held: "The key works. Now hold fn or ⌃⌥, say a sentence, and let go." ([screenshot](06-pill-recording.jpg)); after: "That is all there is to it. Reecho is in the menu bar whenever you need it." ([screenshot](07-try-it-inserted.jpg)). |
| 1.6 | pass | Nothing outside the app and System Settings was needed. Launch to the end of setup took under three minutes of wall clock with an agent clicking; the model step went from opening to "Speech model ready" in under 40 s on this connection. |
| 1.7 | blocked | The pill grew into a capsule with a row of level dots while the key was held ([screenshot](06-pill-recording.jpg)). Whether it moves with the voice cannot be told from a still, and sound was not observed. |
| 1.8 | pass | TextEdit received "The influence which the Timaeus has exercised upon posterity is due partly to a misunderstanding." at the cursor ([screenshot](09-textedit-dictation-and-paste.jpg)). `app.log`: `stopRequested` 18:36:38.132, `inserted by accessibility (verified) in com.apple.TextEdit` 18:36:38.380, 248 ms apart. |
| 1.9 | pass | Against this recording's reference: capital and full stop present, one word differs ("which" for "with"). |
| 1.10 | pass | With the silent file, a 5 s hold inserted nothing and the pill showed "Didn't catch that" ([screenshot](14-silence-didnt-catch-that.jpg)); `app.log` 18:38:16 `processing --cancelRequested--> idle`. |
| 1.11 | pass | After quitting and launching again no setup window appeared, the menu showed "Speech model ready" without a download, and the next dictations worked ([menu](13-menu-after-mic-denied.jpg), `app.log` from 18:37:29). |
| 1.12 | pass | Menu: "Ready: hold fn or ⌃⌥ to dictate, double-press to lock", "Speech model ready" ([screenshot](08-menu-ready.jpg)). |

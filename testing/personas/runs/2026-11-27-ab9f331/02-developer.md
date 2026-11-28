# Run: scenario 2, developer

Steps run: 1 (looked for the setting), 2 and 4, with TextEdit standing in for
VS Code, which is not installed on this machine. The dictated audio was
`clean-2961-960-0001.wav`, so the technical sentences of the script were not
used. Steps 5 to 7 were not run.

| ID | Score | Evidence |
| --- | --- | --- |
| 2.1 | fail | Settings shows "Keys: fn or ⌃⌥ · Esc cancels" as fixed text; only the mode ("Hold to talk") and "Double-press to lock" can be changed ([screenshot](11-settings.jpg)). A keyboard without `fn` can use `⌃⌥`, which is what this run did, so step 1 was not needed. |
| 2.2 | pass | The sentence appeared on the zsh command line and was not run ([screenshot](10-terminal-dictation.jpg)). `app.log` 18:37:06: `inserted by pasteboard (verified) in com.apple.Terminal`, 393 ms after `stopRequested`. |
| 2.3 | blocked | The script's sentences need a voice. Technical vocabulary is measured on the corpus (`technical-proper` in the baseline report). |
| 2.4 | blocked | VS Code is not installed here. In TextEdit the text was inserted at the cursor (scenario 1, 1.8). |
| 2.5 | pass | With `CLIPBOARD-SENTINEL` on the clipboard, ⌘V after the TextEdit dictation pasted `CLIPBOARD-SENTINEL` ([screenshot](09-textedit-dictation-and-paste.jpg)); after the Terminal dictation, which went through the pasteboard, `pbpaste` still returned `CLIPBOARD-SENTINEL`. |
| 2.6 | not run | Browser fields were not exercised in this run; they are in [`testing/insertion-matrix`](../../../insertion-matrix/README.md). |
| 2.7 | not run | Secure input was not exercised in this run. |
| 2.8 | not run | Focus change during processing was not exercised in this run. |
| 2.9 | not run | The tool driving the keyboard cannot press Escape during a hold. Settings names the behaviour ("Esc cancels"). |
| 2.10 | not run | Not checked beyond TextEdit and Terminal, where no stray character appeared ([TextEdit](09-textedit-dictation-and-paste.jpg), [Terminal](10-terminal-dictation.jpg)). |

# App formatting

In **General → Dictation → App Formatting…**, choose **Add App…**, select a
Mac app, then choose a field type and a formatting rule. **Don’t Add a Final
Period** leaves punctuation already produced by the speech model intact.
**Keep Spoken Numbers** disables the formatter’s number conversion, including
spoken years and phone numbers. It does
not change how the speech model writes numbers. **Standard** keeps both
rules enabled.

The rule editor previews how each style formats the same recognized text.
If rules don’t apply, follow **Show Format Text in Dictation Pipeline** from
App Formatting. Turning off **Format Text** bypasses app rules everywhere;
the rules will apply again when you turn it back on.

A field-specific rule overrides an app-wide rule. Reecho checks which app and
field type have focus when dictation starts. If the field type isn’t available,
only the app-wide rule applies. If there’s no matching rule, ordinary
formatting applies. Edit or remove rules in the same sheet.

Rules stay on this Mac. Reecho does not read field contents, selected text,
window titles, clipboard contents, or screenshots to choose a style. Studio
transcription does not use these rules.

## Design and verification

[Superwhisper](https://superwhisper.com/docs/modes/built-in) associates modes
with apps. [Wispr Flow](https://docs.wisprflow.ai/articles/4678293671-feature-context-awareness)
and [Raycast](https://manual.raycast.com/ai/dictation) can also use field
contents. Reecho makes the assignment explicit and uses only app identity
and the focused field’s role. Its styles adjust existing deterministic rules
instead of rewriting the meaning of the dictation.

To check precedence, set **Any Field** to **Don’t Add a Final Period**, then
set a specific field type to **Keep Spoken Numbers**. Dictate the same phrase
with ordinals into a matching field and into another field in the same app.
Use speech that the model transcribes as words; app formatting does not
undo numbers or punctuation the model already wrote.

On macOS 26.6.2, the file-driven Debug dictation path inserted “the tenth
time” in TextEdit’s document body, Safari’s Smart Search field, Finder’s
Go to Folder field, and a native editable `NSComboBox` fixture, with a
matching field-specific rule in each app. The TextEdit Save As field
used the **Any Field** rule and wrote “the 10th time.” Turning off
**Format Text** and dictating into that same Save As field left “the tenth
time” unchanged. Finder’s Go to Folder and TextEdit’s Save As field both
exposed `AXTextField` on this OS version, not `AXComboBox`. This check
used synthesized audio, not a live microphone, and did not submit a
search, open a folder, or save a document.

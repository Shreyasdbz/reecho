# App formatting

In **General → Dictation → App Formatting…**, choose **Add App…**, select a
Mac app, then choose a field type and a formatting rule. **Don’t Add a Final
Period** leaves punctuation already produced by the speech model intact.
**Keep Spoken Numbers** disables the formatter’s number conversion; it does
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

Verify an app-wide rule in an editor, then repeat in an app with no rule.
To verify field precedence, use an app with both single-line and multiline
fields and choose a different rule for one field type.

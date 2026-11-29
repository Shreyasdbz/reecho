# Insertion matrix

Real insertion into real apps, one cell per app, strategy and sample text. A
change to insertion needs a run of this matrix (see `CONTRIBUTING.md`), and
every entry of the per-app table (`InsertionProfiles.measured` in
`packages/ReechoCore/Sources/ReechoCore/Insertion/InsertionProfile.swift`) must
be backed by a row here.

## How to run it

1. Build and start a debug build of the app and grant it Accessibility.
2. Put the cursor in the target field.
3. Run `testing/insertion-matrix/insert.sh <plain|unicode|multiline|paste-last> [auto|accessibility|pasteboard|keyEvents] [delay-seconds] [hold-seconds]`.
   `paste-last` re-inserts the newest history entry through the chain, and
   `hold-seconds` keeps the session in its inserting state that long before
   anything is written, so the history entry can be read (or the app killed)
   while the insertion is pending.
   Use the delay when the script is started from a terminal and focus has to be
   moved to the target by hand. For web fields, open `fields.html` in the
   browser; `#input`, `#area`, `#password` or `#editable` picks the field.
4. For streaming changes, repeat with **Stream dictation text** off and on in
   General. In TextEdit, include insertion at a caret and over selected text
   with existing content before and after it. Check that one Undo restores the
   original content. Switch focus between bursts and check the second target
   stays untouched and History still holds the full transcript.

The script puts a sentinel on the pasteboard, asks the app (through a local
distributed notification that only debug builds listen to) to run a dictation
session that inserts the sample, and prints the outcome the app logged and
whether the pasteboard holds the sentinel again. `auto` is the chain a real
dictation uses; a named strategy runs that strategy alone. The same samples are
in the app's menu under "Debug: Insert Sample Text in 3 s". Check the target by eye
as well: the outcome is what the app believes.

Samples:

| Name | Text |
| --- | --- |
| plain | `The quick brown fox jumps over the lazy dog.` |
| unicode | `Zoë's naïve café in Kraków serves crème brûlée, 東京 ramen and Ελληνικά 👩🏽‍💻🎉.` |
| multiline | four lines, the second with accents and an emoji, the third empty |

## Legend

- **ok**: inserted, and the app read the text back from the target and found it.
- **ok (unverified)**: inserted and seen on screen, but the target does not expose its text, so the app could not check.
- **failed**: the strategy reported failure and inserted nothing; in a chain the next strategy runs.
- **skipped**: the profile excludes the strategy for this text. Key events are not used for text with line breaks unless the profile says Return is safe in that app.
- **refused**: nothing was typed or pasted.
- **not run**: the cell was not exercised.

Each cell lists plain / unicode / multiline when they differ. "Pasteboard
after" is whether the sentinel was back on the pasteboard after the run.

## Results

Run on 2026-11-27, macOS 26.6.2 (25G83), Apple silicon, debug build of this
branch. TextEdit, Notes, Terminal and the Safari text field `auto` cells ran on
the build that includes the merge of the speech engine; the other Safari cells
and the Chrome cells ran on the commit before that merge, which did not touch
insertion code. Every cell marked ok or ok (unverified) was also checked on a
screenshot of the target, including the emoji with skin tone and ZWJ and the
empty line.

The TextEdit row (all 12 cells) was run again on the branch that added the
history store, which wraps the chain (record, insert, record the outcome) but
does not change a strategy; the other rows were not run again for it.

| App | Target | Accessibility | Pasteboard | Key events | Chain (`auto`) | Pasteboard after |
| --- | --- | --- | --- | --- | --- | --- |
| TextEdit 1.20 | rich text document | ok | ok | ok | ok, by Accessibility | restored, all 12 cells |
| Notes 4.13 | note body | ok | ok | ok | ok, by Accessibility | restored, all 12 cells |
| Terminal 2.15 | `cat` reading stdin | failed: element did not accept the text | ok | ok / ok / skipped | ok, by pasteboard | restored, all 12 cells |
| Safari 26.6.2 | `<input type="text">` | failed: accepted, content unchanged | ok | ok / ok / skipped | ok, by pasteboard | restored, all 12 cells |
| Safari 26.6.2 | `<textarea>` | failed: accepted, content unchanged | ok | ok / ok / skipped | ok, by pasteboard | restored, all 12 cells |
| Safari 26.6.2 | `contenteditable` | failed: accepted, content unchanged | ok | ok / ok / skipped | ok, by pasteboard | restored, all 12 cells |
| Safari 26.6.2 | `<input type="password">` | refused (`secureField`) | refused | refused | refused | restored, all 12 cells; field stayed empty |
| Chrome 154.0 | `<input type="text">` | failed: text not exposed | ok (unverified) | ok (unverified) / ok (unverified) / skipped | ok (unverified), by pasteboard | restored, all 12 cells |
| Chrome 154.0 | `<textarea>` | failed: text not exposed | ok (unverified) | ok (unverified) / ok (unverified) / skipped | ok (unverified), by pasteboard | restored, all 12 cells |
| Chrome 154.0 | `contenteditable` | failed: text not exposed | ok (unverified) | ok (unverified) / ok (unverified) / skipped | ok (unverified), by pasteboard | restored, all 12 cells |
| Chrome 154.0 | `<input type="password">` | refused (`secureInputActive`) | refused | refused | refused | restored, all 12 cells; field stayed empty |
| Finder | desktop, no text field (`AXGroup`) | failed: text not exposed | failed: paste not consumed | ok (unverified); nothing to type into | plain only: fell through to key events | not restored: holds the transcript |

Not run:

- Any Electron app (Slack, VS Code, Discord and similar); none is installed. Chrome is the only Chromium app covered.
- Native secure text fields (`NSSecureTextField`, for example a login sheet); only web password fields were exercised.
- Mail, Messages, Xcode, Pages and other native apps; they use the standard profile until they have a row.
- Dictation from the microphone into these apps: the machine has no audio input device. Holding the hotkey ends the session in `failed` with "No microphone found". The cells above were driven by the debug sample, which runs the same session path from `inserting` on.
- Japanese, Chinese or Korean input methods being active while inserting.

## What the results mean for the profiles

- TextEdit and Notes keep the standard order (Accessibility, pasteboard, key events) and allow key events for text with line breaks, since Return only adds a line there.
- Terminal rejects the Accessibility write and Safari accepts it without changing the field, so both start with the pasteboard. The chain would recover anyway (the Safari `auto` rows show the fallback when Safari used the standard order), but starting with the strategy that works saves the failed attempt.
- Chrome does not expose web content to Accessibility unless an assistive technology asked for it, so nothing can be verified there and Chrome starts with the pasteboard. The pasteboard is restored on evidence that Chrome read the staged text.
- In Chrome a password field is recognised by secure keyboard input rather than by the element, which is why the refusal reason differs from Safari.

## Known limits

- When the focused control has an Accessibility role the app does not know and exposes no text (the Finder desktop row), the chain cannot tell it from a custom text view, so it tries. Paste is then not consumed, key events are sent, and the transcript is left on the pasteboard, because there is no evidence the text arrived. Standard non-text controls (buttons, lists, tables, windows) are refused before anything is typed.
- Right after Safari starts, its web content may not be in the Accessibility tree yet. One `auto` run in that state reported ok (unverified) instead of ok; the text was inserted and the pasteboard restored.

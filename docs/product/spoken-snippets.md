# Spoken snippets

Open **Dictionary → Snippets… → Add Snippet**. Enter a name you can say
distinctly, such as “email signature,” and the text you want to insert.
Open **Preview** to check the text, including line breaks, then choose **Save**.
Use **Add Word** for a name or spelling, and **Snippets** for reusable text
such as an email signature. **Jump to…** (⌘K) finds Dictionary for “snippets”
or “text expansion.” Search Settings for “snippets” to find the Pipeline toggle.

Dictate “Insert snippet email signature” on its own. Saying the name by
itself or including the cue inside a longer dictation won’t expand it. An
unknown name is dictated as ordinary text. The cue is in English.

Reecho inserts the saved text as written. If insertion fails, focus the text
field in your destination app, then open **History** and choose **Re-insert
Transcript** from the entry marked **Not inserted**. Reecho closes History and
tries to insert into the app that regains focus. You can also choose **Copy
Transcript** and paste manually. Both actions preserve the expanded text,
including its line breaks.

Edit or delete a snippet in the **Snippets** sheet. Saved snippets stay on this
Mac; they are not part of Dictionary export or sync. Studio recordings and
imports do not expand snippets.

## Design and verification

- [Superwhisper Vocabulary](https://superwhisper.com/docs/get-started/interface-vocabulary)
  applies deterministic replacements. Reecho keeps snippets separate from
  spellings and replacements so a name alone never changes the text.
- [Wispr Flow Snippets](https://docs.wisprflow.ai/articles/5784437944-create-and-use-snippets)
  recommends distinctive spoken triggers. Reecho adds a fixed cue and
  requires that the whole dictation match.
- [Raycast Snippets](https://manual.raycast.com/snippets) recommends
  distinctive typed keywords. Reecho takes the same precaution without
  watching typed keys, reading the screen, or introducing template variables.

The [snippet eval](../../packages/ReechoEvals/Reports/spoken-snippets.md) tests
the command boundary against ordinary text and runs synthesized speech through
the production dictation graph. The [insertion acceptance notes](../../testing/insertion-matrix/spoken-snippet-recovery.md)
record direct multiline insertion in TextEdit and Stickies and both History
recovery actions with synthesized audio.
Before the public release, also
exercise a multiline snippet and a near miss with a microphone in a text
editor, then confirm that History contains what was inserted.

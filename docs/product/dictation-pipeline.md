# Dictation Pipeline

Open **Settings → Dictation Pipeline** to see what happens between recording
and insertion. **Change Speech Profile…** opens Models, where you can compare
and switch speech profiles. Audio preparation and speech recognition are
required. You can turn **Trim Silence**, **Expand Spoken Snippets**, **Format
Text**, and **Apply Dictionary** on or off independently. If you turn off formatting, the speech model can
still supply punctuation and capitalization.

**Format Text** also writes clear English numbers in their usual form:
“twenty five” becomes `25`, “five dollars” becomes `$5`, “twenty percent”
becomes `20%`, and “five thirty PM” becomes `5:30 PM`. A clear year such as
“in nineteen ninety nine” becomes `in 1999`, and a phone cue such as “call
two one two five five five oh one two three” becomes `call (212) 555-0123`.
It leaves ambiguous phrases such as “one of them” and “a couple” as words.
Number conversion skips text inside double or curly quotes. Straight
apostrophes do not mark quoted text for this rule. It leaves expanded snippets
verbatim and backs off if it would change a match while **Apply Dictionary**
is on. To keep spoken numbers in a specific app, choose **Keep Spoken Numbers**
in [App Formatting](app-formatting.md).

In **General → Find a Setting…**, search by stage name (for example, **Apply
Dictionary**) to go directly to that row. Each toggle describes what it
changes in dictation.

**Latest Dictation Timings** shows the stages from the latest completed
dictation pipeline run, including steps that were skipped. These timings
don’t include recording or insertion and aren’t a measure of end-to-end
latency. They stay in memory and reset when you quit. These settings don’t
change Studio transcription or your saved dictionary entries.

## Design rationale

[Superwhisper](https://superwhisper.com/docs/modes/modes) puts speech-model
selection and post-processing in each mode. [Wispr Flow](https://docs.wisprflow.ai/articles/4283510616-auto-cleanup-control-how-much-flow-edits-your-dictation-beta)
exposes cleanup levels, while [Raycast](https://manual.raycast.com/ai/dictation)
groups output and personalization controls in Dictation settings. Reecho
shows the stages in the order they run, keeps required steps visibly on,
and links to the existing model picker rather than adding a second one.

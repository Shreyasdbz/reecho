# Dictation Pipeline

Open **Settings → Dictation Pipeline** to see what happens between recording
and insertion. **Change Speech Profile…** opens Models, where you can compare
and switch speech profiles. Audio preparation and speech recognition are
required. You can turn **Trim Silence**, **Expand Spoken Snippets**, **Format
Text**, and **Apply Dictionary** on or off independently. If you turn off formatting, the speech model can
still supply punctuation and capitalization.

**Clean Up Text** is off by default. Turn it on to remove some repeated
words from English dictation after Format Text. It needs the downloaded
model in **Models** and works entirely on your Mac. It leaves saved
snippets unchanged. If the model can’t confirm an edit in time, Reecho
delivers the same text it would with cleanup off.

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

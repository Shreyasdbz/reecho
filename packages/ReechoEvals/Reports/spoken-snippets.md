# Spoken snippets: accidental expansion guard

`SpokenSnippetEvalTests.ordinaryCorpusReferencesNeverExpand` checks the
nonempty reference texts in [corpus 1.0.0](../../../testing/corpus/manifest.json)
against a populated snippet store. The positive control, “Insert snippet email
signature,” expands. The corpus references do not.

The [dictation graph tests](../../ReechoCore/Tests/ReechoCoreTests/SpokenSnippetTests.swift)
also compare the graph with and without snippets for near misses: a name on
its own, a quoted mention, a command embedded in a longer sentence, a question,
a split line, and an unknown name. Exact commands preserve indentation,
newlines, Unicode, and punctuation without invoking the formatter or dictionary
on the saved text. A corrupt store falls back to ordinary dictation.

This is a text-level regression. It does not measure live recognition of the
English cue or what happens if speech recognition drops surrounding words and
yields a complete command. The two-Mac public-release checks remain open.

## Audio evaluation

Run `scripts/run-snippet-eval.sh` on macOS with the Parakeet model available.
The script renders the [cue and near-miss corpus](../../../testing/corpus/snippets.tsv)
with Samantha, Daniel and Karen, then runs `reecho-eval snippets` through the
production dictation graph with a saved multiline snippet. It requires exact
output for each cue and no expansion for non-cues, and reports each output.

The `parakeet-tdt-v3` run produced:

- Exact cue expansions: **3/3**
- Accidental expansions on near misses: **0/21**

The near misses include the name alone, extra words before and after the cue,
a quoted mention, a question, an unknown name and ordinary dictation. This
synthesized sample does not measure live microphones, destination insertion,
History recovery, or an accidental-expansion rate in ordinary use.

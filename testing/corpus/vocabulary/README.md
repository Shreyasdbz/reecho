# Vocabulary eval corpus

Text for the personal-dictionary eval (`scripts/run-vocabulary-eval.sh`, report
in `packages/ReechoEvals/Reports/vocabulary-parakeet-v3.md`). The audio is not
committed and not fetched; it is synthesized from this text on the machine that
runs the eval, so it is not in `manifest.json` and has no checksum.

- `sentences.tsv`: `id`, `kind`, unused, the sentence written the dictionary's
  way, and for some sentences a respelling that is handed to the synthesizer so
  it pronounces a name the way a person would. `hard` sentences contain
  dictionary terms (names, product names, jargon, acronyms). `distractor`
  sentences contain none, only ordinary words that sound like them ("whisper",
  "shares", "tail ... scale", "oath").
- `dictionary.json`: the dictionary under test, in the app's export format. The
  sounds-like spellings in it were written after reading what the engine wrote
  for the voices Samantha and Daniel, the way a user adds them after seeing a
  wrong transcript. The other voices are held out.

- `report-notes.txt`: what the report says about this corpus, one note per line.

`scripts/run-vocabulary-eval.sh` makes the audio with
`scripts/make-vocabulary-corpus.py` (macOS `say`) and runs it.
This is synthesized speech, not recordings of people: it measures the
dictionary's text handling on the engine's real output, not how people say
these words.

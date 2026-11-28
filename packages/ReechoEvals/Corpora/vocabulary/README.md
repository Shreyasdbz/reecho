# Vocabulary eval corpus

Text for the personal-dictionary eval (`reecho-vocabulary-eval`, report in
`../../Reports/vocabulary-parakeet-v3.md`). The audio is not committed; it is
synthesized from this text.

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

Make the audio with `scripts/make-vocabulary-corpus.py <output-dir>` (macOS `say`).
This is synthesized speech, not recordings of people: it measures the
dictionary's text handling on the engine's real output, not how people say
these words.

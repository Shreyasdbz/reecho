# ADR 0007: Personal dictionary applied by guarded replacement, no second model

Status: accepted, 2026-11-27

## Context

Tier 1 includes a personal dictionary and vocabulary biasing (issue #24). The
technical findings call for a layered stage (retrieve a relevant subset, bias
the decoder, guarded replacement) with an eval that reports recall and
false-flip rate together. The research is in
[`docs/research/personal-vocabulary.md`](../../research/personal-vocabulary.md).

Constraints: the engine is Parakeet TDT v3 through FluidAudio pinned at 0.15.5
(ADR 0004); the app is local-only and every download goes through the pinned,
checksum-verified model store (ADR 0003, ADR 0004); storage follows ADR 0005.

Options considered for getting dictionary terms into the transcript:

- **Bias the recognizer.** Parakeet TDT takes no prompt, and FluidAudio 0.15.5
  exposes no shallow-fusion or trie biasing for its TDT decoder. Doing it
  ourselves means owning a fork of the decoder.
- **FluidAudio's CTC vocabulary rescoring.** Supported by the pinned version,
  but only with a second model (Parakeet CTC 110M, about 102 MB, English only,
  CC BY 4.0 upstream). Measured on our corpus with default settings: 76.9%
  hard-term recall, a dictionary term written into 45.5% of the recordings in
  which none was spoken, and 136 ms added per recording.
- **Guarded replacement on the transcript, pure Swift.** Measured on the same
  corpus: 75.0% recall with a plain list and 86.6% with sounds-like spellings,
  false-flip rates of 6.8% and 11.4% (all from spellings made of two ordinary
  words that sit next to each other, and one invented word), 0.1 ms.
- **LLM rewrite.** Needs a language model; Tier 2.

Numbers are from
[`vocabulary-parakeet-v3.md`](../../../packages/ReechoEvals/Reports/vocabulary-parakeet-v3.md):
synthesized speech, 312 recordings, a 24-term dictionary.

## Decision

- **No second model and no recognizer biasing for Parakeet.** Reecho does not
  download, ship or run the CTC model. No network call is added.
- **The dictionary is applied by a `vocabulary` stage** (`VocabularyStage`),
  last in the default graph, after the rule formatter, so the dictionary decides
  how a term is finally written. The slot is optional: if the dictionary cannot
  be read the transcript passes through and the run reports the fallback.
- **Entries** (`DictionaryEntry`): a term as it should be written, optional
  sounds-like spellings, optional replacement text written instead of the term.
- **Matching** (`VocabularyMatcher`), whole words only, never across
  punctuation other than a space or hyphen:
  1. *Exact.* A run of words (up to four, or as many as the longest saved
     spelling) whose letters and digits equal a term or a sounds-like spelling,
     ignoring case, accents, spaces and hyphens, is written the dictionary's
     way. A term wins over another entry's sounds-like spelling; the longest
     run wins. A spelling that starts or ends with a symbol ("C++", ".NET") is
     not matched by its letters, which are another word's ("C", "net"); such a
     term needs a sounds-like spelling.
  2. *Similar.* A run that is not made only of ordinary words, at least four
     letters long, is replaced by the entry it is closest to when both start
     with the same sound and either they share a sound key (`PhoneticKey`) with
     spelling similarity of at least 0.55, or their spelling similarity is at
     least 0.8 (one letter at most for words up to five letters).
- **The guard is a word list** (`WordLexicon`). The similar pass never replaces
  ordinary words. The English list is SCOWL sizes 10 to 50 with names, about
  73,000 words and 670 KB, bundled in `ReechoCore`; its licence is permissive
  and is shipped beside it and credited in Acknowledgements. A dictation
  language without a list gets the exact pass only, because without a list every
  word of that language would look invented.
- **Retrieval** is the index the matcher builds: exact spellings by key, and
  similar-pass candidates by length, so a run is compared only with entries
  within two letters of its length. The dictionary is read for every recording,
  so an edit applies to the next dictation.
- **Store** (`DictionaryStore`, `SQLiteDictionaryStore`,
  `InMemoryDictionaryStore`): the rules of ADR 0005 in a database of its own,
  `~/Library/Application Support/Reecho/Dictionary/dictionary.sqlite`. One
  table, `entries`: `id` (UUID), `created_at`, `modified_at`, `term`,
  `folded_term` (unique, so a term exists once), `aliases` (JSON array),
  `replacement`. A separate file keeps dictionary sync independent of history,
  which is opt-in for sync (`feature-set.md`). The in-memory store is the
  fallback when the file cannot be opened.
- **Import and export** (`DictionaryTransfer`): export is versioned JSON without
  identifiers or dates. Import reads that, or a plain list or CSV
  (`term,sounds like;sounds like,replacement`), and merges into existing entries.
- **Eval.** `VocabularyEval` reports hard-term recall and false-flip rate per
  arm. `VocabularyReport.verifyDictionaryHasEffect` fails when the dictionary arm
  recalls no more than the baseline, and `reecho-eval vocabulary` calls it, so a
  stage that silently does nothing is an error. The CTC path stays in that tool
  as an opt-in arm (`--ctc-dir`, model supplied by the caller) so the comparison
  can be repeated.

## Consequences

- A plain list fixes case, spacing and near spellings. It does not make the
  recognizer hear a word. Terms the recognizer writes as ordinary words need a
  sounds-like spelling, and a sounds-like spelling made of ordinary words
  rewrites those words everywhere (`cube control`). The Dictionary page says so
  in one line.
- Homophones of ordinary words (Wispr and "whisper") are not recoverable at this
  layer. They need recognizer biasing or sentence context.
- `SpeechEngine` is unchanged. When an engine that takes hints is added
  (Whisper prompt, or a decoder with biasing), it reads the same store; that
  change, and any model it needs, gets its own ADR and the same eval.
- Correction learning (Tier 1) writes to the same store through the protocol.
- iCloud sync (Tier 3) has stable identifiers and modification times; deletions
  will need tombstones, which the schema version allows adding.
- The app grows by the word list (670 KB). Building the matcher per recording
  is linear in the dictionary; dictionaries of hundreds of entries are not yet
  measured.
- The eval corpus is synthesized speech. The numbers show the stage works on
  the engine's real output; they are not a claim about people's speech.

# Personal vocabulary: how to make a dictation app write your words

Research for issue #24, November 2026. It extends section 2 of
[`technical-findings.md`](technical-findings.md) and the Wispr rows of
[`competitive-landscape.md`](competitive-landscape.md). The decision taken from
it is [ADR 0007](../architecture/decisions/0007-personal-dictionary-guarded-replacement.md).

Numbers quoted from a vendor or a paper are theirs and are marked as such.
Numbers marked "our eval" come from
[`vocabulary-parakeet-v3.md`](../../packages/ReechoEvals/Reports/vocabulary-parakeet-v3.md),
which uses synthesized speech.

## 1. The question

The owner asked whether a personal dictionary can be "just a list of words".
The short answer, for the engine Reecho ships (Parakeet TDT v3 through
FluidAudio 0.15.5, ADR 0004):

- A plain list **cannot change what the model hears**. Parakeet TDT takes no
  prompt and FluidAudio 0.15.5 exposes no decoder biasing for it, so a list
  never reaches the recognizer.
- A plain list **can fix how a term is written** when the model already wrote
  it nearly right: wrong case (`GRPC`, `anthropic`), split or joined words
  (`fluid audio`, `A D R`, `re-echo`), or an invented spelling close to the term
  (`Superbase`, `Versal`, `Grafina`). In our eval this takes hard-term recall
  from 25% to 75%.
- A plain list **cannot recover** a term the model wrote as different real
  words (`Whisper` for Wispr, `Oath` for OAuth, `Sir Sha` for Saoirse) without
  also rewriting those words where they are meant. For the far-off spellings the
  user adds a *sounds-like* spelling to the entry (`seersha`), which takes recall
  to 87% in our eval. For true homophones of ordinary words nothing after the
  recognizer can decide; that needs acoustic or context evidence.

## 2. Techniques

### 2.1 Biasing inside the recognizer

| Technique | How it works | Needs | Fit for Reecho today |
| --- | --- | --- | --- |
| Prompt conditioning (Whisper `initial_prompt`) | Terms are passed as if they were earlier transcript | A prompt-capable model | Not Parakeet. Whisper caps the prompt at about 224 tokens, and Superwhisper warns that too many words "confuse the model" ([docs](https://superwhisper.com/docs/get-started/interface-vocabulary)) |
| Shallow fusion with a trie or context graph | During decoding, tokens that continue a dictionary phrase get a score bonus; the bonus is taken back if the phrase is not completed ([Zhao et al., Interspeech 2019](https://www.isca-archive.org/interspeech_2019/zhao19d_interspeech.html); [Le et al. 2021](https://arxiv.org/abs/2104.02194); NeMo "GPU-PB" phrase boosting, [docs](https://docs.nvidia.com/nemo/speech/latest/asr/asr_customization/word_boosting.html)) | Access to the decoder loop | FluidAudio 0.15.5 does not expose it for TDT. Writing our own TDT decoder on the Core ML models would fork the engine |
| Trained contextual biasing (CLAS, contextual RNN-T, TCPGen) | The model has a bias encoder or pointer generator and attends to the list ([Pundak et al. 2018](https://arxiv.org/abs/1808.02480); [Jain et al. 2020](https://arxiv.org/abs/2006.03411); [Sun et al. 2021](https://arxiv.org/abs/2109.00627)) | A model trained for it | Not available for Parakeet; this is the class of thing Wispr does with its own model (below) |
| CTC word spotting and rescoring | A CTC model gives per-frame token probabilities; dictionary terms are searched in them and a detected term replaces the transducer's words when it scores better ([Andrusenko et al. 2024](https://arxiv.org/abs/2406.07096), NeMo "CTC-WS") | CTC log-probabilities | This is FluidAudio's custom vocabulary. Parakeet TDT 0.6B v3 has no CTC head, so it needs a second model. Measured in section 4 |

Shared finding of these papers and of NeMo's documentation: biasing raises
recall on the listed words and raises false accepts with it; every system adds a
guard (a taken-back bonus, a score comparison against the unbiased words,
trained distractors).

### 2.2 Correcting the transcript

| Technique | How it works | Strength | Weakness |
| --- | --- | --- | --- |
| Exact replacement | Find a spelling, write another | Deterministic, explainable | The user must list every wrong spelling |
| Edit-distance or phonetic replacement | Replace words whose letters or sound code are close to a term | Catches spellings the user did not list | False replacements of ordinary words unless guarded |
| LLM rewrite with the dictionary in the prompt | A language model fixes near-misses | Uses sentence context | Latency, a second model, unpredictable edits; a Tier 2 stage |

Handy's custom words are the open-source example of the second row: joined
n-grams, normalized Levenshtein distance and a Soundex bonus, with no check on
whether the original word was a real word
([source](https://github.com/cjpais/Handy/blob/main/src-tauri/src/audio_toolkit/text.rs)).
A user reports that the Soundex bonus rewrote common short words thousands of
times in French dictation
([Handy issue 2436](https://github.com/cjpais/Handy/issues/2436), the reporter's
numbers). The lesson is the guard, not the distance measure.

## 3. What shipping apps do

| App | Recognition hint | Replacement | Learning | Notes |
| --- | --- | --- | --- | --- |
| Wispr Flow | Yes: dictionary words bias its own cloud model | Yes: "corrections", one misspelling to one word | Yes: adds names it sees the user correct; reviewable | [Dictionary docs](https://docs.wisprflow.ai/articles/4052411709-teach-flow-your-words-with-the-dictionary). Wispr reports 69% hard-term recall at a 3.75% false-flip rate, falling to 54% at 1,000 entries (their numbers, see `competitive-landscape.md`) |
| Superwhisper | Yes: words are sent as a prompt to Whisper-family models | Yes: after transcription, case-insensitive | No | [Vocabulary docs](https://superwhisper.com/docs/get-started/interface-vocabulary): "use sparingly" |
| MacWhisper | Prompt for Whisper models | Yes: global find and replace with "case sensitive" and "only separate words" switches, JSON import and export | No | [Docs](https://docs.macwhisper.com/article/37-find-and-replace-in-transcriptions) |
| VoiceInk | Vocabulary guides models that take a prompt and the AI enhancement step | Yes: exact word replacements | Suggests replacements after a correction | [Docs](https://tryvoiceink.com/docs/vocabulary). With Parakeet the recognizer gets no vocabulary, according to a third-party analysis ([Airboard](https://getairboard.com/research/learned-aliases)) |
| Handy | No | Fuzzy custom words (above) | No | False replacements reported |

What Wispr's documentation shows about the product, beyond the model:

- Two jobs, kept apart in the interface: a **word** ("McKenzie", not
  "Mackenzie") and a **correction** (when it writes "Draught", write "Draft").
  It says a correction is the more reliable tool "when it gets a word wrong the
  same way every time".
- Acronyms are entries (`API`, so it is not written "a pie"), and plural forms
  are separate entries.
- Entries are short, duplicates are refused, and punctuation-only entries are
  rejected.
- It learns only names and uncommon proper nouns from the user's edits, and the
  user can review and remove what it learned.

So "how Wispr gets so good" is two things. One is a recognizer trained to use
context and to ignore distractors, which no local open model offers today. The
other is a dictionary that is easy to feed (learning from corrections) and
separates "bias toward this word" from "always rewrite this". Reecho can match
the second now and can add the first when an engine supports it.

## 4. What the pinned FluidAudio supports, measured

Read from the 0.15.5 sources (`ASR/Parakeet/SlidingWindow/CustomVocabulary`):

- `CustomVocabularyContext`, `CtcKeywordSpotter`, `VocabularyRescorer` implement
  CTC word spotting and rescoring. `SlidingWindowAsrManager` has
  `configureVocabularyBoosting`; the batch `AsrManager` Reecho uses has no
  vocabulary parameter, so the pieces have to be called by hand with the token
  timings of the TDT result.
- Parakeet TDT 0.6B v3 has no CTC head. The path needs the separate Parakeet
  CTC 110M model
  ([`FluidInference/parakeet-ctc-110m-coreml`](https://huggingface.co/FluidInference/parakeet-ctc-110m-coreml),
  about 102 MB, English only; a conversion of NVIDIA's `parakeet-tdt_ctc-110m`,
  which NVIDIA publishes under CC BY 4.0, the same licence as the main model).
- A term without CTC token ids is skipped without an error, so a caller that
  forgets to tokenize its terms gets a stage that does nothing (the class of
  bug in [FluidAudio issue 851](https://github.com/FluidInference/FluidAudio/issues/851)).
- FluidAudio's documentation reports 99.4% dictionary recall on an earnings-call
  benchmark (their number).

We ran that path as an arm of our eval, with FluidAudio's default settings, on
312 synthesized recordings and a 24-term dictionary (our eval):

| Arm | Hard-term recall | False-flip rate | Added time per recording |
| --- | --- | --- | --- |
| No dictionary | 25.0% | 0.0% | none |
| Plain list, guarded replacement | 75.0% | 6.8% | 0.1 ms |
| List with sounds-like spellings, guarded replacement | 86.6% | 11.4% | 0.1 ms |
| FluidAudio CTC rescoring | 76.9% | 45.5% | 136 ms |

The CTC arm wrote dictionary terms into almost half of the recordings in which
none was spoken: "He Shreyas the notes" for "he shares the notes", "a Wispr" for
"a whisper", "pgvector" for "vector". Raising its similarity threshold in an
earlier spike removed its fixes before it removed its false flips. All of the
guarded-replacement false flips are of one kind, discussed in section 6.

## 5. Why the guard works

A recognizer that does not know a word does one of two things. It writes an
**invented spelling** (`Superbase`, `Versal`, `Shreas`, `SQ Light`), or it writes
**real words** that sound similar (`whisper`, `oath`, `sir`). The first is safe
to rewrite: nobody dictates "Superbase" meaning anything else. The second is
not. A word list separates the two cases, so the rule is: a sounds-similar
replacement is made only when the recognizer wrote something that is not an
ordinary word. Handy and the CTC rescorer lack that rule, and their false
replacements are exactly the real-word cases.

## 6. What works in the interface

- **A list is the right first screen.** Most entries need only the term.
- **Sounds-like spellings** are the escape hatch for names the model writes far
  from their spelling. They are what Wispr calls a correction and Superwhisper a
  replacement. The user learns the spelling to add from the wrong transcript.
- **Replacement text** covers "write this instead" (an email address for "my
  work email").
- **A sounds-like spelling made of ordinary words is a deliberate trade.**
  `cube control` for kubectl rewrites every "cube control". Our eval's remaining
  false flips are this kind (`tail scale` for Tailscale, `cube control`) plus a
  recognizer-invented `superbase` for "super base".
- **Learning from corrections** removes the work of adding entries. It needs the
  insertion layer to observe edits and is a separate Tier 1 item
  (`feature-set.md`); the store's protocol already has what it needs.
- **Small dictionaries stay accurate.** Wispr and Superwhisper both report
  degradation with size for recognizer biasing. Guarded replacement does not
  bias the recognizer, so its false flips grow only with the number of entries
  whose spelling is close to an invented word; we have not measured large
  dictionaries.

## 7. Not verified

- People's speech. The eval is synthesized; rare names are pronounced by a
  synthesizer, and real accents, noise and hesitation are absent.
- Languages other than English. The ordinary-word list is English; for other
  dictation languages the similar-spelling pass has no list to protect ordinary
  words (see the ADR).
- Dictionaries of hundreds of entries.
- Whether CTC rescoring behaves better with tuned settings on human speech. The
  eval arm is kept so this can be re-measured.

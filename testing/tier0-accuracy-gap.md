# Balanced accuracy gap

Corpus 1.0.0 has 122 recordings and 2,993 scored reference words. On an Apple
M4 Pro VM (macOS 26.6.2), stock Balanced at `59a7f8b` reproduced **134 errors
(4.5% WER)**. The [recorded whisper.cpp 1.9.6 large-v3-turbo run](../packages/ReechoEvals/Reports/tier0-baseline.md)
has **99 errors (3.3%)**: 35 fewer, or 1.17 percentage points before rounding.
The comparator ran on an M5 Pro; the VM rerun did not complete. This analysis
uses the recorded comparator aggregate, not a paired alignment of its transcripts.

## What the errors count

The stock alignment had 87 substitutions, 20 insertions and 27 deletions.
The French, German and Spanish recordings accounted for 15, 6 and 6 errors,
respectively. The technical-names group had 21 errors, the numbers-and-dates group
27, and the long-form group 21. Tags can overlap, and these are all errors on
each group's recordings, not counts of mistakes on the named phenomenon alone.

- **Scoring, punctuation and case.** Both engines use the same `reecho-eval report`
  scorer. It lowercases, strips most punctuation, standardizes curly
  apostrophes but retains apostrophes, and splits hyphens and dashes. Case and
  ordinary sentence punctuation aren't direct penalties. Word boundaries do
  matter: `north-east` and `northeast` score differently, as do `anyone` and
  `any one`. Parenthetical words or initials still count even when parentheses
  disappear, as in `Kruger National Park (KNP)`.
- **Numbers.** The scorer distinguishes digits from number words. References
  also mix conventions. In different recordings, `thirty six` → `36`,
  `2010` → `twenty ten`, and `8 per cent` → `8%` all count against Balanced.
  A diagnostic changed only manually reviewed, equal-value expressions in the
  stock hypotheses to their reference forms, then ran the same report scorer.
  That took Balanced from 134 to 99 errors; aligning reviewed spelling and
  word-boundary variants as well (e.g. `colour`/`color`) took it to 91. This is
  reference-aware rescoring, not a deployable formatter or a new Balanced WER.
  The 35-error reduction happens to equal the recorded gap; without applying
  the same equivalences to Whisper's hypotheses it does **not** allocate that
  gap to numeric forms. Dropping formatting increases aggregate errors from
  134 to 140: it improves long-form (21 → 9) but hurts numbers and dates
  (27 → 50).
- **Names and lexical errors.** `Kruger` → `Krugar`, `Honshu` → `Hanshu`
  and `Uthappa` → `Uhapa` persist after number-form matching. These are
  distinct from casing errors. Names and other substitutions are already
  visible without the formatter. The [separate Dictionary eval](../packages/ReechoEvals/Reports/vocabulary-parakeet-v3.md)
  demonstrates a targeted way to recover known names but also measures false
  replacements. It is not evidence for a global names list or a change in this
  corpus's WER.

## Pipeline and model experiments

Except for the recorded comparators, these are first-pass results from the
same corpus and scorer on the VM. Each probe changed just the named input or
setting. The VM's Core ML compilation intermittently hit a disk-space limit;
one-pass probes are accuracy diagnostics, not timing measurements.

| Variant | Errors / 2,993 | WER |
| --- | ---: | ---: |
| Stock Balanced | 134 | 4.5% |
| Omit rule formatter | 140 | 4.7% |
| Omit edge trim entirely | 132 | 4.4% |
| Increase trim padding from 150 ms to 300 ms / 500 ms | 137 / 140 | 4.6% / 4.7% |
| Cut at pauses within 12 s instead of 15 s | 138 | 4.6% |
| Let FluidAudio chunk long inputs rather than cut at pauses | 230 | 7.7% |
| Pass each recording's manifest language to the decoder | 138 | 4.6% |
| Decoder limits, varied separately: 2 consecutive blanks, 20 symbols per step, 300 tokens per chunk | 134 each | 4.5% each |
| Fast (same weights, GPU encoder requested), [earlier VM run](tier0-vm-follow-up.md) | 134 | 4.5% |
| Accurate (Whisper with Silero VAD and beam search), [recorded M5 Pro run](../packages/ReechoEvals/Reports/speech-profiles.md) | 111 | 3.7% |
| whisper.cpp large-v3-turbo, recorded M5 Pro run | 99 | 3.3% |

**VAD and chunking.** The edge detector discards inputs with no speech and
crops leading and trailing audio, not pauses in the middle. Removing it
entirely saved seven errors on recordings at or below 15 s but added five
on longer ones. It also bypassed the no-speech filter. The earlier VM
ablation had a one-error gain overall (134 → 133); neither run supports
removing the stage outright. The 12 s cap worsened both duration groups.
Routing long inputs to FluidAudio's own chunker raised deletions from 27
to 123. This supports retaining the pause-aware cuts, not removing or
shortening the limit.

**Decoder and model.** The limit probes leave stock WER unchanged; the
manifest language hint increases non-English errors from 27 to 31. It is
stronger information than the app would normally have and doesn't improve
the result even here. Switching Balanced to Fast changes compute
configuration, not model weights, and did not improve WER. The selectable
Accurate profile improves the recorded numbers-and-dates, technical-names
and multilingual groups; its warm 8–12 s p50/p95 are 637.6/852.8 ms against
the 400/700 ms processing budget. Neither that contrast nor the external
comparator isolates the weights: the model, decoder and speech handling
change together. The external run has no warm latency measurement.

## Candidate with a measurable accuracy gain

Keeping the original edges only on speech recordings that fit one Parakeet
window (at most 15 s) retained the detector for no-speech inputs and kept the
existing trim and pause-aware cuts for longer inputs. The full pipeline run,
not just a projection from the no-trim ablation, returned:

| VM measurement | Stock Balanced | Preserve single-window edges | Budget |
| --- | ---: | ---: | ---: |
| Word errors / 2,993 | 134 (4.5%) | 127 (4.2%) | 99 (3.3%) comparator |
| Warm 8–12 s processing p50 / p95 (168 timings per arm) | 398.0 / 429.4 ms | 439.3 / 600.1 ms | 400 / 700 ms |
| No-speech recordings returning text | 0 of 8 | 0 of 8 | 0 |

The seven-error gain came from nine fewer insertions and two more deletions;
substitutions stayed at 87. The gain was confined to recordings at or below
15 s (97 → 90); longer ones stayed at 37. The candidate still trails the
recorded comparator by 28 errors and exceeds the warm median budget. Core ML
also reported a disk-space error while compiling a cache entry; the corpus
finished, but the full report step failed when the compiler warning appeared
in the cold-run JSONL. The numbers above come from the report generated
directly from the two completed corpus JSON files. This is VM diagnostic
evidence, not a clean physical-Mac latency result. No product change was kept.

A symmetric number- and word-form diagnostic on both engines is the next
way to separate scoring sensitivity from recognition quality. Keep the
official WER unchanged and report both scores side by side. The tested
decoder settings do not justify a tuning change; model substitutions should
be compared with the same input and scoring, and must clear the latency
budget before changing the default.

## Spoken-number formatting follow-up

The existing Format Text stage now recognizes contextual English years and
phone-like digit strings, while retaining its cardinal, ordinal, currency,
percentage and time rules. It does not try to force the mixed numeric
conventions of the corpus references. See the
[generated VM corpus comparison](../packages/ReechoEvals/Reports/spoken-numbers.md).

| Corpus 1.0.0 measurement | Before | After |
| --- | ---: | ---: |
| Overall word errors / reference words | 134 / 2,993 (4.5%) | 134 / 2,993 (4.5%) |
| Numbers-and-dates errors / reference words | 27 / 238 (11.3%) | 27 / 238 (11.3%) |
| Warm 8–12 s processing p50 / p95 (168 timings per arm) | 398.0 / 429.4 ms | 416.2 / 455.5 ms |
| No-speech recordings returning text | 0 of 8 | 0 of 8 |

No corpus hypothesis changed. The corpus therefore measures no WER benefit
and does not exercise the new positive cases; the formatter tests exercise
those inputs directly. The report rounds the median warm Format Text stage
to 0.0 ms before and 0.1 ms after, while the measured change in full-pipeline
median was much larger. These were separate VM runs, and Core ML could not
write a cache entry in the after run. The timing comparison does not isolate
the cost of formatting under app load or with a personal Dictionary, and is
not a physical-Mac release measurement.

To reproduce, run the release `reecho-eval run --passes 4` on both revisions
with the same checksum-verified corpus, then run `reecho-eval report`
with the after JSON as `--run` and the before JSON as `--compare`. Use
[`scripts/run-evals.sh`](README.md#the-full-eval-run-manual) for full release
measurements, including cold and idle.

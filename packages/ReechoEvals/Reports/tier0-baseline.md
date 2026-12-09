# Tier 0 baseline: parakeet-tdt-v3

The [spoken-number formatting follow-up](spoken-numbers.md) is a separate VM
baseline comparison. The physical-Mac measurements below are unchanged.

Produced by the eval suite on Apple M5 Pro, 18 cores, 48 GB, macOS 27.2.1 (26B131), Apple Swift version 6.4.2 (swiftlang-6.4.2.1.9 clang-2100.4.1.1).

Reproduce with `scripts/run-evals.sh --compare testing/corpus/work/whisper-cpp-large-v3-turbo.json --notes packages/ReechoEvals/Reports/tier0-baseline-notes.txt`.

Reecho source 4dae9c0-dirty, release build of `reecho-eval`, 4 passes over the corpus; the first pass gives the text.
Pipeline as shipped: resample, edge trim, speech engine, rule formatter. Recordings are files; no microphone and no text insertion are involved.
Balanced is the default profile. This run uses the same verified Parakeet v3 weights and Neural Engine configuration as the earlier baseline.
The external whisper.cpp comparison used one accuracy-only pass over this corpus. The selectable Accurate profile also runs Reecho’s preprocessing and a local speech detector. See speech-profiles.md for its separate measurements.
The idle samples used a temporary application home with the verified Parakeet weights and an empty memo library, dictionary and history.
Engine prepare, median of 10 new processes: install (verify files) 216.2 ms, load Core ML models 110.0 ms, warm-up inference 53.1 ms.

## Corpus

Version 1.0.0: 122 recordings, 22.3 minutes of audio, 2993 reference words.

## Targets

| Metric | Target | Measured | Verdict |
| --- | --- | --- | --- |
| End of speech to text inserted, 10 s utterance, p50 / p95 | 400 ms / 700 ms | 69 ms / 96 ms from the end of the recording to the formatted text, engine warm (168 runs); the insertion leg is not in this number | not measured |
| Word error rate on our dictation set | at or below the best open-source app we measure | 4.4% against 3.3% for whisper.cpp 1.9.6 large-v3-turbo | not met |
| Insertion success across the app matrix | 99.5%, with zero lost transcripts | not part of this suite; see testing/insertion-matrix | not measured |
| Idle CPU | under 1% | 0.07% of one core over 63 s (Reecho.app, release build, engine loaded at launch, no dictation yet) | met |
| Idle memory, app without a model | under 40 MB | 30 MB footprint (Reecho.app, release build, setup at its first step, no model loaded) | met |
| Idle memory, default engine loaded | size of the model files plus at most 60 MB (530 MB for Parakeet v3) | 312 MB footprint (Reecho.app, release build, engine loaded at launch, no dictation yet) | met |
| Empty or silent recording produces text | never | 0 of 8 recordings without speech produced text | met |

## Word error rate

Errors over reference words (recordings). A recording with several tags counts in each.

| Tag | parakeet-tdt-v3 | whisper.cpp 1.9.6 large-v3-turbo |
| --- | --- | --- |
| all speech | 4.4% (133 / 2993, 114) | 3.3% (99 / 2993, 114) |
| clean-read | 3.3% (14 / 430, 24) | 2.6% (11 / 430, 24) |
| noisy | 2.9% (9 / 308, 12) | 2.9% (9 / 308, 12) |
| quiet | 2.2% (5 / 226, 10) | 1.3% (3 / 226, 10) |
| long-form | 3.6% (21 / 576, 3) | 3.0% (17 / 576, 3) |
| accented | 0.4% (1 / 238, 18) | 1.7% (4 / 238, 18) |
| technical-proper | 11.7% (21 / 180, 8) | 8.3% (15 / 180, 8) |
| numbers-dates | 11.3% (27 / 238, 11) | 8.0% (19 / 238, 11) |
| non-english | 5.6% (27 / 484, 24) | 2.7% (13 / 484, 24) |
| lang-fr | 9.0% (15 / 167, 8) | 3.6% (6 / 167, 8) |
| lang-de | 4.0% (6 / 151, 8) | 2.0% (3 / 151, 8) |
| lang-es | 3.6% (6 / 166, 8) | 2.4% (4 / 166, 8) |
| telephone-band | 2.6% (8 / 313, 4) | 2.6% (8 / 313, 4) |

## Recordings without speech

- **parakeet-tdt-v3**: text on 0 of 8.
- **whisper.cpp 1.9.6 large-v3-turbo**: text on 8 of 8.
  - nospeech-silence: Thank you.
  - nospeech-low-noise: .
  - nospeech-keyboard: *Ting*
  - nospeech-room: *sad music*
  - nospeech-fan: so
  - nospeech-music: ¶¶
  - nospeech-kitchen: ご視聴ありがとうございました。
  - nospeech-rain: *Rain*

## Latency

Milliseconds from the end of the recording to the text. Warm: engine loaded, every pass after
the first. Cold: a new process per recording, model on disk, engine not loaded.

| Engine | Condition | p50 | p95 | max | runs |
| --- | --- | --- | --- | --- | --- |
| parakeet-tdt-v3 | warm, 8 to 12 s recordings | 69.2 | 96.1 | 128.7 | 168 |
| parakeet-tdt-v3 | warm, all speech | 68.0 | 216.0 | 587.0 | 342 |
| whisper.cpp 1.9.6 large-v3-turbo | warm, 8 to 12 s recordings | n/a | n/a | n/a | 0 |
| whisper.cpp 1.9.6 large-v3-turbo | warm, all speech | n/a | n/a | n/a | 0 |
| parakeet-tdt-v3 | cold | 449.6 | 532.8 | 568.7 | 10 |
| parakeet-tdt-v3 | engine prepare | 378.1 | 451.5 | 483.2 | 10 |

## Per stage

Median over the recordings with speech of each stage's warm time.

| resample | edge-trim | speech-engine | rule-formatter |
| --- | --- | --- | --- |
| 0.0 ms | 0.1 ms | 66.5 ms | 0.0 ms |

## Idle

| Process | Observed (s) | CPU (% of one core) | Footprint (MB) |
| --- | --- | --- | --- |
| Reecho.app, release build, engine loaded at launch, no dictation yet | 63.7 | 0.07 | 311.6 |
| Reecho.app, release build, setup at its first step, no model loaded | 64.0 | 0.07 | 29.6 |
| reecho-eval, release build, Parakeet loaded after one transcription | 63.7 | 0.0 | 21.6 |

## Sources and licences

| Source | Licence | Files |
| --- | --- | --- |
| [LibriSpeech ASR corpus, test-clean](https://www.openslr.org/12) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | 63 |
| [CSTR VCTK Corpus 0.92](https://datashare.ed.ac.uk/handle/10283/3443) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | 18 |
| [FLEURS, dev split](https://huggingface.co/datasets/google/fleurs) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | 47 |
| [Open Speech Repository, American English, 8 kHz](https://www.voiptroubleshooter.com/open_speech/) | [Open Speech Repository terms](https://www.voiptroubleshooter.com/open_speech/) | 4 |
| [Wikimedia Commons: Typing on Keychron V1 Ultra (Red Linear Switch).wav](https://commons.wikimedia.org/wiki/File:Typing_on_Keychron_V1_Ultra_(Red_Linear_Switch).wav) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | 1 |
| [Wikimedia Commons: Sounds made by a fan.wav](https://commons.wikimedia.org/wiki/File:Sounds_made_by_a_fan.wav) | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) | 1 |
| [Wikimedia Commons: Geräusche aus einem Chemie-Lehrsaal 20240827 C1003.wav](https://commons.wikimedia.org/wiki/File:Ger%C3%A4usche_aus_einem_Chemie-Lehrsaal_20240827_C1003.wav) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | 1 |
| [Wikimedia Commons: Satie Gymnopedie No 3 performed by Michael Laucke.flac](https://commons.wikimedia.org/wiki/File:Satie_Gymnopedie_No_3_performed_by_Michael_Laucke.flac) | [Public domain](https://commons.wikimedia.org/wiki/Help:Public_domain) | 1 |
| [Wikimedia Commons: FRITURA Y CUBIERTOS.wav](https://commons.wikimedia.org/wiki/File:FRITURA_Y_CUBIERTOS.wav) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | 1 |
| [Wikimedia Commons: 360703 eguobyte large-crowd-medium-distance-stereo.wav](https://commons.wikimedia.org/wiki/File:360703_eguobyte_large-crowd-medium-distance-stereo.wav) | [CC0](https://creativecommons.org/publicdomain/zero/1.0/) | 1 |
| [Wikimedia Commons: Rain and wind in London 2026 08 28.wav](https://commons.wikimedia.org/wiki/File:Rain_and_wind_in_London_2026_08_28.wav) | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) | 1 |

# Tier 0 baseline: parakeet-tdt-v3

Produced by the eval suite on Apple M4 Pro (Virtual), 12 cores, 16 GB, macOS 26.6.2 (25G83), Apple Swift version 6.4 (swiftlang-6.4.0.34.1 clang-2100.3.34.1).

Reproduce with `scripts/run-evals.sh --compare testing/corpus/work/whisper-cpp-large-v3-turbo.json --notes packages/ReechoEvals/Reports/tier0-baseline-notes.txt`.

App, ReechoCore and engine sources as on `main` at 1b2a1bb, with the eval suite added by the change that carries this report (the later commit 7371351 on `main` changes the hotkey and the pill, not the pipeline, and was not re-measured); release build of `reecho-eval`, 4 passes over the corpus; the first pass gives the text.
Pipeline as shipped: resample, edge trim, speech engine, rule formatter. Recordings are files; no microphone and no text insertion are involved.
The machine is a virtual Mac. Repeat on hardware before treating the latency and memory numbers as the product's.
Quiet speech: 7 of the 10 `quiet` recordings (the three attenuated by 40 dB and the four recorded at a very low level) gave no text at all, because the edge trim stage found no speech in them and the engine was never called. The three attenuated by 25 dB were transcribed. whisper.cpp has no such gate: it transcribed the quiet recordings and also wrote text for all 8 recordings without speech.
Long form: in two of the three recordings of more than a minute the transcript is missing passages (169 words for a 207-word reference, 166 for 212).
Numbers: the references are scored as written, so "15th" against "fifteenth" counts as an error for every engine; this is part of the `long-form` and `numbers-dates` rates.
whisper.cpp was run by `scripts/compare-whisper-cpp.py --model large-v3-turbo --passes 1` (whisper-server, Metal, language detected per recording). With one pass there is no warm latency for it, so latency is not compared.
Idle memory with the engine loaded is not stable on this machine: an earlier run of this suite on the same day measured a footprint of 505 MB for the app and 495 MB for the eval tool. Treat the figure as unsettled until it is measured on hardware.
Engine prepare, median of 10 new processes: install (verify files) 199.3 ms, load Core ML models 73.9 ms, warm-up inference 199.1 ms.

## Corpus

Version 1.0.0: 122 recordings, 22.3 minutes of audio, 2993 reference words.

## Targets

| Metric | Target | Measured | Verdict |
| --- | --- | --- | --- |
| End of speech to text inserted, 10 s utterance, p50 / p95 | 400 ms / 700 ms | 159 ms / 172 ms from the end of the recording to the formatted text, engine warm (168 runs); the insertion leg is not in this number | not measured |
| Word error rate on our dictation set | at or below the best open-source app we measure | 13.0% against 3.3% for whisper.cpp 1.9.6 large-v3-turbo | not met |
| Insertion success across the app matrix | 99.5%, with zero lost transcripts | not part of this suite; see testing/insertion-matrix | not measured |
| Idle CPU | under 1% | 0.06% of one core over 63 s (Reecho.app, release build, engine loaded at launch, no dictation yet) | met |
| Idle memory, app without a model | under 40 MB | 21 MB footprint (Reecho.app, release build, setup at its first step, no model loaded) | met |
| Idle memory, default engine loaded | size of the model files plus at most 60 MB (530 MB for Parakeet v3) | 391 MB footprint (Reecho.app, release build, engine loaded at launch, no dictation yet) | met |
| Empty or silent recording produces text | never | 0 of 8 recordings without speech produced text | met |

## Word error rate

Errors over reference words (recordings). A recording with several tags counts in each.

| Tag | parakeet-tdt-v3 | whisper.cpp 1.9.6 large-v3-turbo |
| --- | --- | --- |
| all speech | 13.0% (389 / 2993, 114) | 3.3% (99 / 2993, 114) |
| clean-read | 3.0% (13 / 430, 24) | 2.6% (11 / 430, 24) |
| noisy | 3.2% (10 / 308, 12) | 2.9% (9 / 308, 12) |
| quiet | 72.6% (164 / 226, 10) | 1.3% (3 / 226, 10) |
| long-form | 18.4% (106 / 576, 3) | 3.0% (17 / 576, 3) |
| accented | 0.4% (1 / 238, 18) | 1.7% (4 / 238, 18) |
| technical-proper | 11.7% (21 / 180, 8) | 8.3% (15 / 180, 8) |
| numbers-dates | 11.8% (28 / 238, 11) | 8.0% (19 / 238, 11) |
| non-english | 5.2% (25 / 484, 24) | 2.7% (13 / 484, 24) |
| lang-fr | 7.8% (13 / 167, 8) | 3.6% (6 / 167, 8) |
| lang-de | 4.0% (6 / 151, 8) | 2.0% (3 / 151, 8) |
| lang-es | 3.6% (6 / 166, 8) | 2.4% (4 / 166, 8) |
| telephone-band | 6.7% (21 / 313, 4) | 2.6% (8 / 313, 4) |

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
| parakeet-tdt-v3 | warm, 8 to 12 s recordings | 158.8 | 171.8 | 177.6 | 168 |
| parakeet-tdt-v3 | warm, all speech | 156.7 | 247.7 | 524.8 | 342 |
| whisper.cpp 1.9.6 large-v3-turbo | warm, 8 to 12 s recordings | n/a | n/a | n/a | 0 |
| whisper.cpp 1.9.6 large-v3-turbo | warm, all speech | n/a | n/a | n/a | 0 |
| parakeet-tdt-v3 | cold | 632.8 | 655.3 | 655.4 | 10 |
| parakeet-tdt-v3 | engine prepare | 470.9 | 490.9 | 492.5 | 10 |

## Per stage

Median over the recordings with speech of each stage's warm time.

| resample | edge-trim | speech-engine | rule-formatter |
| --- | --- | --- | --- |
| 0.0 ms | 0.1 ms | 156.3 ms | 0.0 ms |

## Idle

| Process | Observed (s) | CPU (% of one core) | Footprint (MB) |
| --- | --- | --- | --- |
| Reecho.app, release build, engine loaded at launch, no dictation yet | 63.7 | 0.06 | 391.0 |
| Reecho.app, release build, setup at its first step, no model loaded | 64.0 | 0.16 | 21.2 |
| reecho-eval, release build, Parakeet loaded after one transcription | 63.9 | 0.0 | 378.6 |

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

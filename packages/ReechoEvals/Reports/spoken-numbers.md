# Tier 0 baseline: parakeet-tdt-v3

Produced by the eval suite on Apple M4 Pro (Virtual), macOS 26.6.2 (25G83).

Reproduce with `reecho-eval run --passes 4; reecho-eval report --compare BEFORE.json`.

Diagnostic VM comparison; same pipeline at 59a7f8b before and on 9f828ce with spoken-number changes after. App idle, cold run and insertion were not measured in this report.
Core ML reported a disk-space error while writing a cache entry; all four corpus passes completed. Do not use this timing run as release sign-off.

## Corpus

Version 1.0.0: 122 recordings, 22.3 minutes of audio, 2993 reference words.

## Targets

| Metric | Target | Measured | Verdict |
| --- | --- | --- | --- |
| End of speech to text inserted, 10 s utterance, p50 / p95 | 400 ms / 700 ms | 416 ms / 456 ms from the end of the recording to the formatted text, engine warm (168 runs); the insertion leg is not in this number | not met |
| Word error rate on our dictation set | at or below the best open-source app we measure | 4.5% against 4.5% for Balanced before number formatting changes | met |
| Insertion success across the app matrix | 99.5%, with zero lost transcripts | not part of this suite; see testing/insertion-matrix | not measured |
| Idle CPU | under 1% | no Reecho.app sample | not measured |
| Idle memory, app without a model | under 40 MB | no Reecho.app sample | not measured |
| Idle memory, default engine loaded | size of the model files plus at most 60 MB (530 MB for Parakeet v3) | no Reecho.app sample | not measured |
| Empty or silent recording produces text | never | 0 of 8 recordings without speech produced text | met |

## Word error rate

Errors over reference words (recordings). A recording with several tags counts in each.

| Tag | parakeet-tdt-v3 | Balanced before number formatting changes |
| --- | --- | --- |
| all speech | 4.5% (134 / 2993, 114) | 4.5% (134 / 2993, 114) |
| clean-read | 3.0% (13 / 430, 24) | 3.0% (13 / 430, 24) |
| noisy | 3.2% (10 / 308, 12) | 3.2% (10 / 308, 12) |
| quiet | 2.2% (5 / 226, 10) | 2.2% (5 / 226, 10) |
| long-form | 3.6% (21 / 576, 3) | 3.6% (21 / 576, 3) |
| accented | 0.4% (1 / 238, 18) | 0.4% (1 / 238, 18) |
| technical-proper | 11.7% (21 / 180, 8) | 11.7% (21 / 180, 8) |
| numbers-dates | 11.3% (27 / 238, 11) | 11.3% (27 / 238, 11) |
| non-english | 5.6% (27 / 484, 24) | 5.6% (27 / 484, 24) |
| lang-fr | 9.0% (15 / 167, 8) | 9.0% (15 / 167, 8) |
| lang-de | 4.0% (6 / 151, 8) | 4.0% (6 / 151, 8) |
| lang-es | 3.6% (6 / 166, 8) | 3.6% (6 / 166, 8) |
| telephone-band | 2.9% (9 / 313, 4) | 2.9% (9 / 313, 4) |

## Recordings without speech

- **parakeet-tdt-v3**: text on 0 of 8.
- **Balanced before number formatting changes**: text on 0 of 8.

## Latency

Milliseconds from the end of the recording to the text. Warm: engine loaded, every pass after
the first. Cold: a new process per recording, model on disk, engine not loaded.

| Engine | Condition | p50 | p95 | max | runs |
| --- | --- | --- | --- | --- | --- |
| parakeet-tdt-v3 | warm, 8 to 12 s recordings | 416.2 | 455.5 | 490.2 | 168 |
| parakeet-tdt-v3 | warm, all speech | 416.2 | 1340.9 | 2902.9 | 342 |
| Balanced before number formatting changes | warm, 8 to 12 s recordings | 398.0 | 429.4 | 491.0 | 168 |
| Balanced before number formatting changes | warm, all speech | 397.3 | 1232.0 | 2851.4 | 342 |
| parakeet-tdt-v3 | cold | n/a | n/a | n/a | 0 |
| parakeet-tdt-v3 | engine prepare | n/a | n/a | n/a | 0 |

## Per stage

Median over the recordings with speech of each stage's warm time.

| resample | edge-trim | speech-engine | rule-formatter |
| --- | --- | --- | --- |
| 0.0 ms | 0.1 ms | 415.3 ms | 0.1 ms |

## Idle

Not measured.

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

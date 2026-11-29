# Speech profile comparison

On the Apple M5 Pro used for this run, Fast saved about 7 ms at the median for short dictations. Accurate took about half a second longer and made 22 fewer word errors than Balanced across 2,993 reference words. Balanced remains the default for new and existing installations.

| Release pipeline | Fast | Balanced | Accurate |
| --- | ---: | ---: | ---: |
| Word errors / reference words | 134 / 2,993 | 133 / 2,993 | 111 / 2,993 |
| Word error rate | 4.5% | 4.4% | 3.7% |
| Under 5 seconds of speech, warm p50 | 49.1 ms | 55.9 ms | 531.5 ms |
| 8–12 seconds of speech, warm p50 | 62.4 ms | 69.2 ms | 637.6 ms |
| 8–12 seconds of speech, warm p95 | 75.5 ms | 96.1 ms | 852.8 ms |
| Speech recordings that returned text | 114 / 114 | 114 / 114 | 114 / 114 |
| Recordings without speech that returned text | 0 / 8 | 0 / 8 | 0 / 8 |

## Where the errors occurred

A recording can belong to several groups. The accented and long-form groups each had fewer errors with Parakeet. The biggest gains with Whisper came from French, German and Spanish together, numbers and dates, and technical names.

| Recordings | Reference words | Fast errors | Balanced errors | Accurate errors |
| --- | ---: | ---: | ---: | ---: |
| Clean read (24) | 430 | 13 | 14 | 12 |
| Noisy (12) | 308 | 10 | 9 | 9 |
| Quiet (10) | 226 | 5 | 5 | 4 |
| Long-form (3) | 576 | 21 | 21 | 25 |
| Accented (18) | 238 | 1 | 1 | 3 |
| Technical names (8) | 180 | 21 | 21 | 16 |
| Numbers and dates (11) | 238 | 27 | 27 | 19 |
| French, German and Spanish (24) | 484 | 27 | 27 | 14 |
| Telephone-band (4) | 313 | 9 | 8 | 9 |

## Method

The release build ran the same preprocessing, model factory and formatting used by the app on corpus 1.0.0, 22.3 minutes of public and derived audio. Fast and Balanced share the Parakeet TDT v3 weights and request different Core ML compute units for the encoder. Accurate runs Whisper large-v3-turbo with beam search and a Silero speech detector. The first pass provided the transcripts. Timings cover the pipeline from recorded samples through formatted text and exclude microphone capture, model preparation and insertion into another app.

Measured on Apple M5 Pro, macOS 27.2.1. Fast and Accurate each had two warm passes. Balanced used three warm passes from the [release baseline](tier0-baseline.md). The under-5-second group contained 23 recordings, and the 8–12-second group contained 56. GPU load and the Mac model can change the latency ranking. This corpus covers four languages.

Whisper without the speech detector emitted output on six of the eight no-speech recordings during development. The final Accurate pipeline checks the entire utterance for speech before decoding and discards output containing only symbols. It returned text on every quiet recording. In a separate synthetic check of the detector, Accurate transcribed all six short replies from the macOS Samantha voice, including “yes” and “no” (0.59–1.08 seconds). The table uses only the versioned corpus.

## Reproduce

Run the following from the repository root on macOS. On first use the script downloads the versioned corpus and verified model weights. It runs three passes per profile and writes transcripts, individual timings and the generated comparison to `testing/corpus/work/`.

```sh
scripts/eval-speech-profiles.sh
```

[Corpus sources and licences](../../../testing/corpus/README.md) · [Profile design and model provenance](../../../docs/architecture/decisions/0011-selectable-local-speech-models.md)

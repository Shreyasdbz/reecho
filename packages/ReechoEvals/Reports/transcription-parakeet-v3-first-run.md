# Transcription eval: parakeet-tdt-v3

Produced by `TranscriptionEval` on Apple M4 Pro (Virtual), 12 cores, 16 GB, macOS 26.6.2, Swift 6.4, release build.
Corpus (not committed): 4 LibriSpeech dev-clean utterances (human read speech, CC BY 4.0, via the hf-internal-testing/librispeech_asr_dummy dataset), Open Speech Repository Harvard list 1 (human, 8 kHz telephone band), 4 sentences from macOS `say -v Samantha` (synthetic), 4 s of digital silence and 4 s of low-level noise.
WER uses `WordErrorRate` normalization; LibriSpeech references spell out "mister", so "Mr" counts as an error.
Run: reecho-parakeet-eval, 4 passes, model directory deleted beforehand so prepare includes the 483 MB download.
Engine prepare split: install (verify files, download what is missing) 4637.4 ms, load Core ML models 2314.8 ms, warm-up inference 214.3 ms.

| Metric | Value |
| --- | --- |
| Recordings | 11 |
| Word error rate, all recordings | 1.8% (4 errors in 225 words) |
| Recordings without speech that produced text | 0 of 2 |
| Engine prepare (verify, load and warm up the model) | 7166.7 ms |

## Per recording

First pass is the first time the pipeline sees the recording after the engine is prepared;
warm is the median of the later passes. Times are milliseconds for the whole pipeline.

| Recording | Audio (s) | Words | WER | First pass (ms) | Warm (ms) |
| --- | --- | --- | --- | --- | --- |
| librispeech-1272-128104-0000.flac | 5.9 | 17 | 5.9% | 159.4 | 163.8 |
| librispeech-1272-128104-0001.flac | 4.8 | 10 | 0.0% | 148.3 | 153.8 |
| librispeech-1272-128104-0002.flac | 12.5 | 32 | 0.0% | 182.5 | 182.1 |
| librispeech-1272-128104-0003.flac | 9.9 | 24 | 0.0% | 168.1 | 169.8 |
| say-email.aiff | 6.1 | 18 | 0.0% | 184.4 | 168.9 |
| say-note.aiff | 6.0 | 19 | 0.0% | 200.9 | 166.4 |
| say-technical.aiff | 6.4 | 20 | 0.0% | 166.7 | 167.4 |
| say-short.aiff | 1.9 | 5 | 0.0% | 141.8 | 142.2 |
| harvard-list1-8khz.wav | 33.6 | 80 | 3.8% | 2326.7 | 267.9 |
| silence.wav | 4.0 | 0 | 0.0% | 10.5 | 3.5 |
| room-noise.wav | 4.0 | 0 | 0.0% | 6.5 | 3.5 |

## Per stage

Milliseconds per stage, first pass / warm.

| Recording | resample | edge-trim | speech-engine | rule-formatter |
| --- | --- | --- | --- | --- |
| librispeech-1272-128104-0000.flac | 0.0 / 0.0 | 0.1 / 0.1 | 159.3 / 163.7 | 0.0 / 0.0 |
| librispeech-1272-128104-0001.flac | 0.0 / 0.0 | 0.1 / 0.0 | 148.2 / 153.8 | 0.0 / 0.0 |
| librispeech-1272-128104-0002.flac | 0.0 / 0.0 | 0.2 / 0.2 | 182.3 / 181.9 | 0.0 / 0.0 |
| librispeech-1272-128104-0003.flac | 0.0 / 0.0 | 0.1 / 0.1 | 167.9 / 169.7 | 0.0 / 0.0 |
| say-email.aiff | 3.6 / 2.6 | 0.1 / 0.1 | 180.7 / 165.2 | 0.0 / 0.0 |
| say-note.aiff | 3.0 / 2.8 | 0.1 / 0.1 | 197.9 / 163.2 | 0.0 / 0.0 |
| say-technical.aiff | 2.8 / 3.5 | 0.1 / 0.1 | 163.8 / 163.6 | 0.0 / 0.0 |
| say-short.aiff | 1.2 / 1.1 | 0.0 / 0.0 | 140.6 / 141.1 | 0.0 / 0.0 |
| harvard-list1-8khz.wav | 11.6 / 10.6 | 0.3 / 0.4 | 2314.5 / 256.3 | 0.3 / 0.1 |
| silence.wav | 10.4 / 3.5 | 0.1 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| room-noise.wav | 6.5 / 3.5 | 0.1 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |

## Transcripts

- **librispeech-1272-128104-0000.flac**
  - reference: mister quilter is the apostle of the middle classes and we are glad to welcome his gospel
  - output: Mr Quilter is the apostle of the middle classes, and we are glad to welcome his gospel.
- **librispeech-1272-128104-0001.flac**
  - reference: nor is mister quilter's manner less interesting than his matter
  - output: Nor is mister Quilter's manner less interesting than his matter.
- **librispeech-1272-128104-0002.flac**
  - reference: he tells us that at this festive season of the year with christmas and roast beef looming before us similes drawn from eating and its results occur most readily to the mind
  - output: He tells us that at this festive season of the year, with Christmas and roast beef looming before us, similes drawn from eating and its results occur most readily to the mind.
- **librispeech-1272-128104-0003.flac**
  - reference: he has grave doubts whether sir frederick leighton's work is really greek after all and can discover in it but little of rocky ithaca
  - output: He has grave doubts whether Sir Frederick Leighton's work is really Greek after all, and can discover in it but little of Rocky Ithaca.
- **say-email.aiff**
  - reference: Hi Maria, thanks for the update. Please send the quarterly report to the whole team before Friday afternoon.
  - output: Hi Maria, thanks for the update. Please send the quarterly report to the whole team before Friday afternoon.
- **say-note.aiff**
  - reference: Remember to book the dentist appointment, pick up the dry cleaning, and call the landlord about the broken heater.
  - output: Remember to book the dentist appointment, pick up the dry cleaning, and call the landlord about the broken heater.
- **say-technical.aiff**
  - reference: The pipeline resamples the recording, trims the silence at both ends, and passes what is left to the speech engine.
  - output: The pipeline resamples the recording, trims the silence at both ends, and passes what is left to the speech engine.
- **say-short.aiff**
  - reference: Sounds good, see you tomorrow.
  - output: Sounds good. See you tomorrow.
- **harvard-list1-8khz.wav**
  - reference: The birch canoe slid on the smooth planks. Glue the sheet to the dark blue background. It's easy to tell the depth of a well. These days a chicken leg is a rare dish. Rice is often served in round bowls. The juice of lemons makes fine punch. The box was thrown beside the parked truck. The hogs were fed chopped corn and garbage. Four hours of steady work faced us. A large size in stockings is hard to sell.
  - output: The birch canoe slid on the smooth planks. Glue the sheet to the dark blue background. It is easy to tell the depth of a well. These days a chicken leg is a rare dish. Rice is often served in round bowls. The juice of lemons makes fine punch. The box was thrown beside the park truck. The hogs were fed chopped corn and garbage. Four hours of steady work faced us. A large size in stockings is hard to sell.
- **silence.wav**
  - reference: (no speech)
  - output: (no text)
- **room-noise.wav**
  - reference: (no speech)
  - output: (no text)

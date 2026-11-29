# Studio speaker evaluation, November 28, 2026

Reecho 0.4.1, Apple M5 Pro with 48 GB of memory, macOS 27.2.1. Studio imported each WAV into a new library and ran its production speaker estimator from the beginning, with FluidAudio 0.15.5 and the pinned segmentation and embedding models at revision `7eab74f3463c736418d0eb10296261ae581146c9`.

## Recordings and scoring

The inputs are the 16 human meetings in the [pinned AMI mirror](https://huggingface.co/datasets/FluidInference/ami-corpus-mirror/tree/722d8891643e1e4dc62cfd0d198fa05a1646c3cc), with mixed headset audio and AMI's manual annotations. Credit to the [AMI Meeting Corpus](https://groups.inf.ed.ac.uk/ami/corpus/), licensed under CC BY 4.0. Audio and transcripts stay out of this repository.

Reecho's scorer compares the predicted turns with annotated word intervals on 10 ms frames over each complete recording. It includes overlap and silence, applies no boundary collar, and matches anonymous labels once per recording to maximize correctly assigned speaker time. DER is missed speech plus extra speech plus speech attributed to the wrong voice, divided by annotated speaker time. It can exceed 100%. AMI leaderboard scores use other scoring regions. Transcription accuracy is a separate measurement.

## Results

### Complete meetings

16 recordings, 9.06 hours; speaker-time-weighted DER=33.3%.

| Recording | Seconds | Reference voices | Estimated voices | Miss | Extra | Wrong voice | DER |
|---|---:|---:|---:|---:|---:|---:|---:|
| EN2002a | 2142.7 | 4 | 7 | 26.3% | 1.8% | 14.2% | 42.2% |
| EN2002b | 1786.8 | 4 | 5 | 25.3% | 2.1% | 7.0% | 34.4% |
| EN2002c | 2972.3 | 3 | 5 | 22.3% | 1.2% | 2.9% | 26.4% |
| EN2002d | 2209.9 | 4 | 6 | 26.6% | 2.3% | 6.7% | 35.6% |
| ES2004a | 1049.4 | 4 | 4 | 19.7% | 2.5% | 3.0% | 25.1% |
| ES2004b | 2345.5 | 4 | 7 | 11.9% | 3.0% | 19.8% | 34.7% |
| ES2004c | 2334.4 | 4 | 9 | 11.1% | 4.0% | 16.1% | 31.2% |
| ES2004d | 2222.3 | 4 | 5 | 18.7% | 3.3% | 4.2% | 26.1% |
| IS1009a | 838.8 | 4 | 5 | 16.5% | 4.7% | 37.8% | 58.9% |
| IS1009b | 2052.3 | 4 | 6 | 13.4% | 1.9% | 22.2% | 37.5% |
| IS1009c | 1820.8 | 4 | 4 | 10.2% | 2.7% | 20.4% | 33.3% |
| IS1009d | 1944.5 | 4 | 5 | 15.4% | 3.8% | 10.5% | 29.7% |
| TS3003a | 1505.6 | 4 | 4 | 18.4% | 3.1% | 4.9% | 26.4% |
| TS3003b | 2210.3 | 4 | 4 | 9.2% | 5.4% | 11.7% | 26.3% |
| TS3003c | 2570.0 | 4 | 4 | 13.5% | 3.8% | 14.5% | 31.7% |
| TS3003d | 2618.2 | 4 | 4 | 21.3% | 4.0% | 16.9% | 42.3% |

### Independent one-minute excerpts

3 recordings, 0.05 hours; speaker-time-weighted DER=18.8%.

| Recording | Seconds | Reference voices | Estimated voices | Miss | Extra | Wrong voice | DER |
|---|---:|---:|---:|---:|---:|---:|---:|
| Pair | 60.0 | 2 | 1 | 21.3% | 0.0% | 0.0% | 21.3% |
| Solo | 60.0 | 1 | 1 | 5.4% | 0.6% | 0.0% | 6.0% |
| Trio | 60.0 | 3 | 2 | 15.7% | 0.2% | 10.9% | 26.7% |

The model produced extra speaker IDs in ten of the sixteen complete meetings. It missed a voice in both short multi-speaker clips. A correct count can still conceal attribution errors, as in IS1009c. Keep speaker labels in beta and check the audio before assigning a quote. These recordings do not establish Bluetooth call quality or performance on a second physical Mac.

For a duration check, EN2002a followed immediately by EN2002b was processed as one 65.5-minute file. All saved turns fell inside the recording and the last turn reached 3929.6 seconds. This tests sustained processing on one Mac. A continuous live hour-long call and a second physical configuration remain open.

## Reproduce

For the historical estimator, check out tag `v0.4.2`. The [0.4.3 comparison](speaker-evaluation-0.4.3.md) uses a separate model bundle. Use an empty working directory with the 16 `sdm/*.Mix-Headset.wav` files and `annotations/ami_public_manual_1.6.2.zip` from the mirror revision above, all at its root. Install the speaker models once through Studio. From the repository root run the following with `corpus` set to that working directory.

```sh
export REECHO_SPEAKER_MODELS="$HOME/Library/Application Support/Reecho/Models/meeting-speakers-7eab74f3"
REECHO_MEETING_CORPUS="$corpus" swift test --package-path packages/ReechoParakeet --filter estimatePublicMeetingTurns
uv run --with scipy python testing/meetings/score-ami.py "$corpus"

python3 testing/meetings/make-ami-clips.py "$corpus" "$corpus/clips"
REECHO_MEETING_CORPUS="$corpus/clips" swift test --package-path packages/ReechoParakeet --filter estimatePublicMeetingTurns
uv run --with scipy python testing/meetings/score-ami.py "$corpus/clips"
```

Each clip is a contiguous minute with one, two or three annotated voices. The windows were selected from the annotations before running inference on the clips. Each clip starts with a fresh speaker model session.

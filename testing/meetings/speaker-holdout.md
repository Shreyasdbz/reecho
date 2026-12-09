# Studio speaker attribution holdout

The shipped Community-1 estimator scored **20.0% DER** on six new synthesized recordings. It identified neither the overlapping nor the isolated 430 ms interruptions as a third voice. It also split voices in the longest mixed fixture. No estimator change was made.

## Results

The opt-in `estimatePublicMeetingTurns` test imported each WAV through `MeetingAudioImport`, then called the same `MeetingSpeakerModel.estimate` Studio uses. The run used a 16 GiB Apple Silicon VM (`VirtualMac2,1`, macOS 26.6.2), the shipped FluidAudio 0.15.5 configuration, and 21 hash- and size-verified model artifacts at revision `7eab74f3463c736418d0eb10296261ae581146c9`. No ASR or generated summary was involved.

| Fixture | Audio | Reference → estimated IDs | Miss | Extra | Wrong voice | DER | Estimate wall time |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Clean alternating voices | 20 s | 2 → 2 | 0.0% | 3.0% | 0.0% | 3.0% | 1.199 s |
| Overlap, including one quieter overlapping turn | 23 s | 2 → 2 | 2.2% | 2.3% | 0.0% | 4.5% | 0.906 s |
| Sparse speech with prolonged silence | 38 s | 2 → 2 | 0.0% | 4.4% | 0.0% | 4.4% | 0.611 s |
| Brief third-speaker replies, overlapping and isolated | 25 s | 3 → 2 | 6.3% | 2.5% | 0.0% | 8.8% | 0.917 s |
| Two same-gender synthesized voices | 24 s | 2 → 2 | 0.0% | 2.5% | 0.0% | 2.5% | 0.827 s |
| Mixed, including turns across 10-second boundaries | 62 s | 3 → 4 | 2.9% | 2.6% | 45.8% | 51.2% | 2.019 s |
| First 24 seconds of mixed, estimated independently | 24 s | 3 → 3 | 3.1% | 2.2% | 23.2% | 28.5% | 0.981 s |

The pooled results below exclude the excerpt so the same audio isn't counted twice. Speaker labels are matched once per recording, including when breaking out conditions. The interruption and boundary rows overlap the other rows.

| Condition | Annotated speaker-time | Miss / extra / wrong speaker-time | DER or false alarm |
| --- | ---: | ---: | ---: |
| All six recordings | 97.37 s | 2.21 / 2.59 / 14.65 s | 20.0% DER |
| Single-speaker frames | 77.77 s | 0.43 / 0.30 / 12.87 s | 17.5% DER |
| Overlapping speech | 19.60 s | 1.78 / 0.00 / 1.78 s | 18.2% DER |
| Brief interruption windows | 3.01 s | 1.72 / 0.00 / 0.00 s | 57.1% DER; 0 of 4 interruption turns attributed to the third voice |
| Within 0.5 s of 10, 20, 30, or 50 s in the mixed recording | 5.59 s | 0.43 / 0.15 / 1.14 s | 30.8% DER |
| Reference silence | 0.00 s | 0.00 / 2.29 / 0.00 s | 2.2% of 104.43 s of silence marked active; DER is undefined |

DER follows the [AMI scorer](ami-evaluation.md): missed, extra and wrongly attributed speaker-time divided by reference speaker-time, with a recording-wide one-to-one speaker mapping, 10 ms frames, overlap included, and no collar. Unlike AMI's manual word annotations, the synthetic references cover each entire trimmed utterance, including pauses within it. The fixture using same-gender voices is a proxy, not a measured similarity ranking. Absolute scores are not directly comparable with the historical AMI corpus.

## What this establishes

- **Keep speaker estimates in beta.** The 25-second interruption fixture missed the isolated reply at 23.00–23.43 s as well as the overlapping reply. `MeetingTurn.supportedEstimates` removes a brief one-off turn only if a sustained estimate covers it; the final output has no covering estimate at 23 s. The isolated miss therefore cannot be explained by the brief-overlap filter. For the overlapping miss, this run did not distinguish upstream segmentation or clustering from post-processing.
- The full mixed fixture produced four IDs for three reference voices; the independent prefix had three IDs but still missed the third voice's interruption. A matching count is not evidence of correct attribution. The 62-second fixture is not an hour-long soak. The estimator, audio importer/reader, and turn filter are unchanged from the `v0.4.3` tag; this is new evidence for those paths, not a separate run of the released 0.4.3 binary.
- **No clear code fix was established.** The fixtures expose short-turn misses and label errors, but do not isolate a threshold, clustering rule or model change that improves both without trading one error for the other. There was no production tuning on the holdout.

## Resource observations

[ADR 0013](../../docs/architecture/decisions/0013-grounded-local-meeting-analysis.md#targets-and-release-gates) budgets 300 MiB of model assets, 768 MiB incremental peak physical footprint, and wall time ≤0.25× audio duration. The bundle was **20.6 MiB**. The first file in the test process, including model setup, took **0.060×** its duration; subsequent estimates were **0.016×–0.041×**. The process started inference at **8,881,792 bytes** physical footprint and reached a lifetime peak of **506,579,648 bytes**: **474.6 MiB** above that starting point. This includes the test process and is not an isolated per-file peak, an idle-memory measurement, or release sign-off. The 8 GiB baseline, second physical Mac, hour-long recording and headset/route changes remain open under [#94](https://github.com/Shreyasdbz/reecho/issues/94).

## Reproduce

Use macOS with `say`, Python 3, FFmpeg, and the installed Studio speaker bundle. The generator places locally synthesized utterance stems at fixed offsets, trims each stem at the first and last sample at or above 2% of peak, and writes tightly paired sample-based references with a SHA-256 for each WAV. Voices may render differently on another macOS version; keep the generated audio and annotations together. Audio, embeddings, and generated turns are not checked in.

```sh
python3 testing/meetings/speaker-holdout.py generate "$fixtures"
REECHO_MEETING_CORPUS="$fixtures" \
REECHO_SPEAKER_MODELS="$HOME/Library/Application Support/Reecho/Models/meeting-speakers-community-7eab74f3" \
  swift test --package-path packages/ReechoParakeet --filter estimatePublicMeetingTurns
python3 testing/meetings/speaker-holdout.py score "$fixtures"
```

The runner prints `SPEAKER_EVAL` lines with the filename, estimate wall seconds, starting physical bytes, prior lifetime peak bytes, and final lifetime peak bytes. The scorer prints integer 10 ms counts by condition. Divide the sum of `miss`, `extra` and `wrong` by `ref` for DER. For silence divide `active` by `frames`; for brief-speaker recall divide `brief_correct` by `brief`.

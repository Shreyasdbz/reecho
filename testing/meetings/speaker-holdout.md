# Studio speaker attribution holdout

The shipped Community-1 estimator scored **20.0% DER** in the original six-recording synthetic evaluation. It identified neither the overlapping nor the isolated 430 ms interruptions as a third voice. It also split voices in the longest mixed fixture.

## Follow-up: tuning and held-out comparison

The split was fixed before the sweep. Tuning used the original clean, sparse, and interruption recordings plus a new mixed recording. Held-out used the original overlap, similar-voice, and 62 s mixed recordings plus a new 66 s mixed recording with different synthesis stems and two 409 ms replies. The 24 s prefix stays in the held-out split with its parent but is excluded from pooling. Legacy fixtures share some stems across splits, and their original baseline results were already public; the new 66 s fixture is the independent check, not a substitute for an unseen human corpus.

To advance, a variant needed lower pooled tuning DER. For deployment it would also need lower held-out pooled DER, no held-out condition DER increase above 2 percentage points, no silence false alarm increase above 0.5 points, no loss of correctly attributed brief turns, and the ADR 0013 resource budgets. A brief turn counts as attributed when the recording-wide matched voice covers at least half the annotated turn.

None of the tuning variants lowered pooled DER. No candidate advanced. Before running held-out inference, two diagnostic settings were fixed: `embed035`, the less aggressive of two tied shorter minimums, and `distance070`, the less aggressive of two tied looser clustering thresholds. They target the two reported failure modes, respectively, and cannot be promoted based on these diagnostic comparisons.

### Tuning only

Each row changes one setting from the shipped configuration. `embed` changes FluidAudio's `embedding.minSegmentDurationSeconds`, which FluidAudio 0.15.5 also uses as a minimum for emitted segments. `distance` is the Euclidean cut on unit embeddings, converted to the cosine value accepted by FluidAudio. This changes agglomerative clustering before VBx; it is not a cap on speaker count.

| Variant | Change | Pooled DER | Interruption DER | Brief replies attributed | Sparse IDs (ref. 2) | Mixed IDs (ref. 3) |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `shipped` | None | 18.08% | 82.95% | 0/4 | 2 | 3 |
| `unfiltered` | Skip Reecho's short covered-turn filter | 18.08% | 82.95% | 0/4 | 2 | 3 |
| `embed035`, `embed025` | Segment minimum 1.00 → 0.35 or 0.25 s | 18.43% | 82.95% | 0/4 | 2 | 3 |
| `distance050` | Tighter clustering cut, 0.60 → 0.50 | 18.08% | 82.95% | 0/4 | 2 | 3 |
| `distance070`, `distance080` | Looser cut, 0.60 → 0.70 or 0.80 | 22.14% | 82.95% | 0/4 | 1 | 3 |
| `stride0075` | Segmentation step ratio 0.10 → 0.075 (1.00 → 0.75 s) | 18.10% | 83.33% | 0/4 | 2 | 3 |
| `reembed020` | Minimum zero-vote span 0.40 → 0.20 s | 18.08% | 82.95% | 0/4 | 2 | 3 |
| `gap003` | Same-speaker gap fill 0.10 → 0.03 s | 18.08% | 82.95% | 0/4 | 2 | 3 |

Skipping Reecho's filter did not improve interruption scores on the tuning recordings. FluidAudio's reconstruction drops standalone output segments below the configured minimum, but lowering it did not recover the tuning replies. The sweep does not establish whether segmentation detected each reply or whether clustering gave it the right identity. The tuning mixed recording also had the right total ID count to start with, so it could not independently confirm a fix for phantom IDs.

### Held-out diagnostics

| Condition | Shipped | `embed035` | `distance070` |
| --- | ---: | ---: | ---: |
| Pooled DER (97.59 s annotated speaker-time) | 41.10% | 38.31% | 29.22% |
| Single-speaker DER | 43.89% | 36.58% | 29.36% |
| Overlap DER | 22.58% | 34.01% | 19.42% |
| Brief interruption-window DER | 56.95% | 57.29% | 56.95% |
| Brief turns attributed | 0/4 | 2/4 | 0/4 |
| Boundary-window DER | 51.69% | 71.67% | 50.28% |
| Silence frames marked active | 2.40% | 2.57% | 2.40% |

| Held-out recording | Reference IDs | Estimated IDs: shipped / `embed035` / `distance070` | DER: shipped / `embed035` / `distance070` |
| --- | ---: | ---: | ---: |
| 02: Overlap | 2 | 2 / 2 / 2 | 4.45% / 4.45% / 4.45% |
| 05: Similar-voice proxy | 2 | 2 / 2 / 2 | 2.50% / 2.50% / 2.50% |
| 06: 62 s mixed | 3 | 4 / 4 / 2 | 51.23% / 50.61% / 15.03% |
| 07: Independent prefix, not pooled | 3 | 3 / 3 / 2 | 28.50% / 26.98% / 5.32% |
| 09: New 66 s mixed | 3 | 1 / 2 / 1 | 68.49% / 60.83% / 68.49% |

**Decision: keep the shipped estimator unchanged.** The shorter minimum recovered both 430 ms replies in the legacy 62 s recording but neither new reply. It worsened overlap by 11.42 percentage points and boundary DER by 19.98 points, despite reducing pooled DER. Looser clustering reduced wrong-speaker time in the 62 s recording, but reduced four IDs to **two**, not three; it also collapsed the two speakers in the sparse tuning recording to one. The new 66 s recording still had just one ID and neither brief reply was recovered. The pooled gain doesn't show that this threshold separates real brief speakers from phantom ones. No threshold was adjusted after seeing the held-out results.

On the 16 GiB Apple Silicon VM (macOS 26.6.2), all three held-out runs used the same 21 SHA-256 and byte-count-verified model artifacts (20.60 MiB). Each used a fresh test process. Cold estimates were 0.051× / 0.038× / 0.040× audio duration; the slowest estimate per run was 0.051× / 0.040× / 0.040×. The largest process physical footprint above the pre-inference baseline was 508.3 / 504.5 / 495.6 MiB respectively. These observations are within the 0.25×/768 MiB budgets on these files. They are single-process observations, not evidence of an improvement in speed or memory, and not validation on baseline 8 GiB hardware or on a live hour-long call. [#94](https://github.com/Shreyasdbz/reecho/issues/94) remains open; the next useful comparison is on independent human recordings with one-off third-speaker replies and repeated phantom IDs, including sparse and overlapping cases.

## Original results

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

For the follow-up, first generate separate folders; the scorer checks that each manifest belongs to the requested split. Estimate only the tuning folder during the sweep. Save each log and JSON score before the next variant overwrites the turn files. After fixing the diagnostic settings, run those settings and `shipped` on the held-out folder.

```sh
root="$HOME/studio-speaker-eval"
python3 testing/meetings/speaker-holdout.py generate "$root/tuning" --split tuning
python3 testing/meetings/speaker-holdout.py generate "$root/held-out" --split held-out

split=tuning
variant=embed035
REECHO_MEETING_CORPUS="$root/$split" \
REECHO_SPEAKER_MODELS="$HOME/Library/Application Support/Reecho/Models/meeting-speakers-community-7eab74f3" \
REECHO_SPEAKER_VARIANT="$variant" \
  swift test --package-path packages/ReechoParakeet --filter estimatePublicMeetingTurns \
  > "$root/$split-$variant.log" 2>&1 &&
python3 testing/meetings/speaker-holdout.py score "$root/$split" --split "$split" \
  > "$root/$split-$variant.json"
```

The split-specific scorer also reports `brief_turns_correct` out of `brief_turns`. The fixture and variant controls belong to the opt-in eval runner; Studio doesn't expose or select the experimental settings.

# Studio speaker detection, 0.4.2 and 0.4.3

On November 29, 2026 we ran both versions on the same public AMI mixed-headset recordings on an Apple M5 Pro with 48 GB of memory. The eight complete meetings are new to this project's evaluation. Each one-minute test starts a new speaker session with access only to that clip.

| Evaluation | 0.4.2 DER | 0.4.3 DER |
|---|---:|---:|
| Original three regression minutes | 18.8% | 8.6% |
| Four validation meetings (2.40 h) | 31.5% | 15.2% |
| Eight validation minutes | 30.2% | 23.0% |
| Four confirmation meetings (2.00 h) | 23.3% | 14.8% |
| Ten confirmation minutes | 24.6% | 25.9% |

## What changed

The streaming estimator created a new speaker when a window did not match its stored voices. Later windows could not reconcile that decision. In short conversations the evidence went the other way: the old pipeline discarded subsecond segments and often lacked clean, isolated speech for the quieter participant. On the original Solo, Pair and Trio minutes it returned one, one and two labels. The new estimator returned one, two and three.

Studio now compares overlapping windows across the recording, includes simultaneous speech when extracting voice evidence, and can reconsider segments left without an assignment. During validation the first offline configuration merged distinct voices. The pinned FluidAudio implementation interprets its clustering input as cosine similarity. We converted the Community-1 unit-vector distance to that scale. We froze the configuration before opening the confirmation waveforms. The scorer uses reference annotations only after inference.

## Results by recording

DER is missed, extra and wrongly attributed speaker-time divided by annotated speaker-time. Lower is better. The scorer includes overlap, uses 10 ms frames and applies no collar. The tables use word-level AMI annotations, so detected speech in unannotated stretches counts as extra. A minute with little annotated speech can exceed 100% DER. Group totals weight by reference speaker-time.

A separate split diagnostic counts additional estimated IDs whose strict majority belongs to the same reference person. It requires at least one second of support while that person speaks alone. The full validation set went from seven extra IDs to zero. The full confirmation set went from four to zero. Unowned IDs still occur: EN2003a had three annotated speakers and four estimates after rechecking.

### Full validation

| Recording | Voices | IDs before → after | DER before → after |
|---|---:|---:|---:|
| EN2001a | 5 | 4 → 5 | 26.8% → 9.7% |
| ES2005a | 4 | 4 → 4 | 38.9% → 30.1% |
| IS1000a | 4 | 8 → 4 | 39.1% → 27.2% |
| TS3004a | 4 | 6 → 4 | 44.1% → 24.3% |

### Full confirmation

| Recording | Voices | IDs before → after | DER before → after |
|---|---:|---:|---:|
| EN2003a | 3 | 4 → 4 | 17.9% → 13.0% |
| ES2006a | 4 | 5 → 4 | 39.1% → 17.2% |
| IS1002b | 4 | 5 → 4 | 13.7% → 11.0% |
| TS3005a | 4 | 4 → 4 | 37.4% → 23.5% |

### Validation minutes

| Recording | Voices | IDs before → after | DER before → after |
|---|---:|---:|---:|
| EN2001a-2 | 2 | 2 → 2 | 7.9% → 7.7% |
| EN2001a-3 | 3 | 1 → 2 | 53.6% → 21.4% |
| ES2005a-1 | 1 | 1 → 1 | 184.6% → 187.1% |
| IS1000a-1 | 1 | 1 → 1 | 9.1% → 2.7% |
| IS1000a-2 | 2 | 3 → 3 | 151.4% → 138.5% |
| IS1000a-3 | 3 | 3 → 3 | 28.7% → 56.3% |
| TS3004a-1 | 1 | 1 → 1 | 6.6% → 4.2% |
| TS3004a-3 | 3 | 1 → 2 | 39.2% → 30.5% |

### Confirmation minutes

| Recording | Voices | IDs before → after | DER before → after |
|---|---:|---:|---:|
| EN2003a-3 | 3 | 1 → 2 | 40.3% → 39.9% |
| ES2006a-1 | 1 | 1 → 1 | 7.8% → 4.4% |
| ES2006a-2 | 2 | 2 → 2 | 7.4% → 5.0% |
| ES2006a-3 | 3 | 2 → 2 | 19.7% → 16.9% |
| IS1002b-1 | 1 | 1 → 2 | 80.5% → 113.9% |
| IS1002b-2 | 2 | 2 → 2 | 6.7% → 5.9% |
| IS1002b-3 | 3 | 3 → 3 | 8.9% → 8.0% |
| TS3005a-1 | 1 | 2 → 2 | 787.3% → 791.5% |
| TS3005a-2 | 2 | 2 → 2 | 6.9% → 7.2% |
| TS3005a-3 | 3 | 2 → 2 | 67.1% → 77.0% |

Short conversations remain the hardest case. Both versions missed the third voice in ES2006a-3. On IS1000a-3 the new version returned the right count but assigned more speech to the wrong person. Keep speaker estimates in beta and listen to the passage before attributing a quote.

## Signed app walkthrough

In a disposable macOS 26.6.2 guest, we opened a Studio recording with a 0.4.2 estimate, rechecked it, then named a speaker from the turn list. The CAF audio, notes and transcript retained their checksums. Both the signed app’s MCP command and the plugin helper returned the name entered in Studio on a timed test passage under separate grants. The guest returned two speakers on Trio, where the physical Mac returned three. These results describe the tested machine and input format; a speaker count can vary across configurations.

## Reproduction

Get the listed meeting IDs from the [pinned AMI audio mirror](https://huggingface.co/datasets/ggfox00000/dia-AMICorpus-all/tree/a249db53de253a3a0a864c93a51d613159dfec7c), under `amicorpus/<meeting>/audio/<meeting>.Mix-Headset.wav`. Put each cohort's four WAVs and the [manual annotation ZIP](https://huggingface.co/datasets/FluidInference/ami-corpus-mirror/tree/722d8891643e1e4dc62cfd0d198fa05a1646c3cc/annotations) in its own directory. The clip generator fixes the starts selected from the annotations before inference: the first non-overlapping complete minute with each of one, two or three speakers and at least one second per voice.

Run each pair from separate checkouts of 0.4.2 (`6af74bf`) and 0.4.3, on identical local input. Enable speaker detection once in each version to install its verified bundle. Set `REECHO_SPEAKER_MODELS` to its directory under `~/Library/Application Support/Reecho/Models` (0.4.2 uses `meeting-speakers-7eab74f3`, 0.4.3 uses `meeting-speakers-community-7eab74f3`). Use the 0.4.3 Python tools for both runs.

```sh
python3 "$tools/make-ami-clips.py" "$corpus" "$clips" --cohort confirmation
for inputs in "$corpus" "$clips"; do
  REECHO_MEETING_CORPUS="$inputs" swift test --package-path packages/ReechoParakeet --filter estimatePublicMeetingTurns
  uv run --with scipy python "$tools/score-ami.py" "$inputs" --speaker-detail
done
```

Repeat with the validation directory and `--cohort validation`. Preserve the generated `*.turns.json` before switching versions. Use `--turns-dir` to score a saved run against the original input. The [original three regression minutes](ami-evaluation.md) use the default clip generator selection. The repository contains no meeting audio or voice embeddings.

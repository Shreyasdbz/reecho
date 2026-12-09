# Tier 0 follow-up on one Mac VM

Source: `66fdf15`. Apple M4 Pro (Virtual), macOS 26.6.2 (25G83).
This does not replace the [release evaluation on two physical Macs](tier0-release.md).

## Accuracy

Ran `scripts/run-evals.sh --skip-app` on the checksum-verified corpus 1.0.0.
The release evaluator ran the default Balanced profile through resampling,
edge trim, Parakeet TDT v3, and rule formatting. It scored the first of
four passes. This uses files, not the microphone or the insertion chain.
It returned no text on all eight no-speech recordings. App idle CPU and
memory were not sampled; VM workloads overlapped, so the file-to-text
timings are not release evidence.

| Run | Word error rate | Word errors / reference words |
| --- | ---: | ---: |
| Balanced, stock VM run | 4.5% | 134 / 2,993 |
| Balanced, formatter omitted | 4.7% | 140 / 2,993 |
| Balanced, edge trim omitted | 4.4% | 133 / 2,993 |
| Fast, same Parakeet weights with GPU encoder requested | 4.5% | 134 / 2,993 |
| whisper.cpp 1.9.6 large-v3-turbo, [recorded M5 Pro baseline](../packages/ReechoEvals/Reports/tier0-baseline.md) | 3.3% | 99 / 2,993 |

The comparison value is from the checked-in report on the same corpus,
not a completed whisper.cpp run on this VM.

The diagnostic runs used the same corpus and evaluator scoring, with one pass
per arm. To reproduce them, use `reecho-eval run --passes 1 --profile fast`
for Fast; for each Balanced ablation, temporarily filter just the named
stage out of `Pipeline.dictation(engine:)` in `runCorpus` and rebuild
`reecho-eval`. Score the resulting runs with `reecho-eval report`.

Disabling formatting increased total errors: it reduced long-form errors
but increased numbers-and-dates errors. The long-form references count word
forms such as `fifteenth` and digits such as `15th` differently, so this is
not evidence that formatting lost those spoken words. French, German and
Spanish errors were unchanged without formatting. Removing edge trim
improved some technical-name and multilingual cases but worsened
long-form and numbers-and-dates cases; the net gain was one fewer word
error. Fast returned the same hypotheses as Balanced. The VM test compared
the requested compute configurations, not where Core ML actually executed
each model.

These checks rule out dropping either stage or switching to Fast as a
fix for the overall shortfall. They do not isolate every remaining
recognizer error or rule out more targeted changes. No pipeline change is
justified by these runs.

## Insertion and recovery

Built and ran an ad-hoc-signed Debug app with an isolated, initially empty
History. Ran `testing/insertion-matrix/insert.sh` with `auto` against a new
TextEdit document (1.20) and the local matrix fields in Safari (26.6.2) and
Chrome (154.0.8037.93). The harness starts at the transcript; it does not
exercise microphone capture or recognition. The VM reported no audio input
device. macOS required administrator authorization to grant the Debug app
Accessibility, so the app refused before running any strategy.

| Target | Harness input | Logged outcome | Recovery observed |
| --- | --- | --- | --- |
| TextEdit document | Plain | `accessibilityPermissionMissing` | Exact transcript in History; document empty |
| TextEdit document | Unicode | `accessibilityPermissionMissing` | Exact transcript in History; document empty |
| Chrome textarea | Multiline | `accessibilityPermissionMissing` | Full text in History, including emoji and blank line |
| Safari text field | Plain | `accessibilityPermissionMissing` | Copied the failed entry from History and checked the exact clipboard text |
| TextEdit document | `paste-last` after the plain sample | `accessibilityPermissionMissing` | Same refusal; the existing failed entry remained in History |

The sentinel was restored in each harness run. That shows the refusal left
the clipboard alone, not that automatic clipboard fallback worked: this
refusal happens before the pasteboard strategy runs. The History copy is a
separate, manual recovery path; pasting into TextEdit reproduced the exact
failed Safari transcript. These blocked cells do not measure the
healthy default-chain delivery rate or successful Paste Last. Automatic
clipboard fallback on an unconsumed paste, the rest of the matrix, physical
shortcut and permission recovery, and live end-of-speech-to-insertion latency
still need a signed candidate with Accessibility enabled on the two Macs.

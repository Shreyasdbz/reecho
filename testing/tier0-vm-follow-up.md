# Tier 0 follow-up on one Mac VM

Apple M4 Pro (Virtual), macOS 26.6.2 (25G83).
This does not replace the [release evaluation on two physical Macs](tier0-release.md).

## Accuracy

Ran `scripts/run-evals.sh --skip-app` at `66fdf15` on the checksum-verified corpus 1.0.0.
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

### With Accessibility enabled

On the `810d392` base, granted Accessibility to the ad-hoc Debug build
and injected samples with `testing/insertion-matrix/insert.sh … auto`. Checked
the intended field against the exact fixture, not just the app log. The
harness starts at the transcript; it does not exercise capture or recognition.
The VM had no audio input device. Evidence filenames below are relative to
`/Users/devin/shots/tier0-vm/` on the test VM.

| Target | Harness input | Result | Evidence |
| --- | --- | --- | --- |
| TextEdit 1.20, new document | Plain | Exact text via Accessibility; prior clipboard restored | `live-textedit-plain.log` |
| Safari 26.6.2, matrix textarea | Multiline | Exact text via pasteboard; prior clipboard restored, including on the fixed build | `live-safari-area.log`, `live-safari-area-after-fix.log` |
| Chrome 158.0.8127.108, matrix textarea | Multiline | Exact text via pasteboard, verified independently because Chrome did not expose the field through Accessibility; prior clipboard restored | `live-chrome-area.log`, `live-chrome-area.png` |
| Stickies 10.3, new note | Plain | Exact text via Accessibility; prior clipboard restored | `live-stickies.log`, `live-stickies.png` |
| Safari 26.6.2, paste-blocking textarea | Multiline | Undelivered on both builds. Before the fix, Reecho reported unverified insertion and restored the prior clipboard. After the fix, it reported failure and kept the exact transcript on the clipboard and in History. A manual paste from that clipboard into TextEdit matched exactly. | `live-automatic-clipboard-fallback.log`, `live-fallback-before-fix.png`, `live-fallback-after-fix.log`, `live-fallback-recovery.png` |
| TextEdit 1.20, new document | `paste-last` | Exact text via Accessibility for a plain entry, then for the failed Safari multiline entry on the fixed build; prior clipboard restored both times | `live-paste-last.log`, `live-paste-last-after-fix.log` |

In the controlled comparison, the baseline build had 5 planned default-chain
attempts: 4 delivered, 1 undelivered but recoverable from History, and 0 lost.
The focused rerun on the fixed build had 2 default-chain attempts: 1 delivered,
1 intentionally undeliverable but recoverable from both clipboard and History,
and 0 lost. The two Paste Last attempts were separate recovery checks, both
delivered. Focus-setup retries and the forced-paste diagnostic are not matrix
cells.

To reproduce the clipboard case, focus a local Safari textarea whose `keydown`
handler cancels Command-V with `preventDefault()` without accessing the
clipboard. Run `insert.sh multiline auto` and check that the field stays
empty and `LC_ALL=en_US.UTF-8 pbpaste` equals the sample. The multiline
sample deliberately skips synthetic Return in Safari. The original strategy
accepted a pasteboard read even when the exposed field stayed unchanged;
Reecho cannot identify which process requested the data. If a pasteboard read
leaves a readable field unchanged after the verification window, Reecho
reports an interruption and keeps the transcript on the clipboard. It does
not try to type it again: a no-echo prompt can accept a paste without
changing its visible text. The Terminal case is covered by a regression
test, not a live VM measurement. The read-based path is unchanged when the
target does not expose its text.

### Before Accessibility was granted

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

The sentinel was restored in all five permission-refusal runs. This shows the refusal left
the clipboard alone, not that automatic clipboard fallback worked: this
refusal happens before the pasteboard strategy runs. The History copy is a
separate, manual recovery path; pasting into TextEdit reproduced the exact
failed Safari transcript. The remaining matrix cells, physical shortcut and
permission recovery, live microphone capture, end-of-speech-to-insertion
latency, and two-Mac release sign-off remain unmeasured.

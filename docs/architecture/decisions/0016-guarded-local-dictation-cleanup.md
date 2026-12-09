# ADR 0016. Guarded local dictation cleanup

Proposed. Debug-only experiment; not approved for Release builds.

## Decision

In Debug builds, **Clean Up Text** is off by default. When enabled, it
runs after **Format Text** and before **Apply Dictionary**, using the
selected app formatting style. Turning off Format Text also skips
cleanup. A snippet expansion bypasses both stages and is delivered
verbatim. Release builds omit cleanup from the graph, stage controls,
Settings search and Latest Dictation Timings, even if a Debug build
previously enabled it. Studio transcription is unchanged.

Reuse the verified Qwen2.5 1.5B Instruct Q4_K_M file and native Apple
silicon llama.cpp runtime from [ADR 0015](0015-local-studio-summaries.md).
The Models page offers the same explicit, checksum-verified download.
Cleanup never installs or repairs a model, adds no network request, and
sends no text or audio off-device. Studio retains its existing preference
for Apple Intelligence. Dictation uses the same downloadable model on
supported Macs; Apple Foundation Models reported `deviceNotEligible` in
the development VM.

## Guard and fallback

Do not deliver model-generated text. The deterministic candidate removes
only the second `the` and its following space from one interior, lowercase
` the the ` in a 40–512 UTF-8 byte, single-line English transcript. Nothing
else is normalized, rewritten or added. Quoted text and multiple or
overlapping repetitions are ineligible. Numbers and all text outside the
edit are byte-identical. The local name tagger rules out edits overlapping
identified names, including titles it recognizes. Name recognition is
imperfect; approval is restricted to a repeated article and the model is
instructed to decline names, titles, quotations and uncertain edits.

Leave the original alone if the input or candidate matches a Dictionary
term, alias, written replacement or fuzzy rule; this prevents the edit from
changing how the later Dictionary stage decides what to write. Never pass
saved snippet text or the Dictionary contents to the model. The model
sees only the original and candidate, and can approve the edit with `1`
or decline with `0`. Any other response, error, missing model, busy
runtime, unreadable Dictionary, or missed deadline leaves the exact
original stage payload intact. The remaining enabled stages still run,
so insertion and History receive the same bytes as they would without
cleanup. Cancelling the dictation cancels delivery instead of inserting
the fallback.

## Budgets and release evidence

- Allow inference 250 ms before falling back. Target at most 250 ms p95
  added processing time on eligible inputs, including guard checks.
  Measure this separately from capture and insertion. Do not wait for
  cancelled inference to unwind; ignore any late result.
- Cap cleanup at 1,024 context tokens and eight generated tokens. Allow
  only one llama.cpp inference at a time, shared with Studio; do not
  keep weights resident between runs. Budget at most 1.5 GiB incremental
  peak process physical footprint and no sustained idle footprint
  increase against [ADR 0006](0006-idle-memory-target.md).

### VM evaluation

The [cleanup eval](../../../testing/README.md#guarded-dictation-cleanup-manual)
replayed 122 corpus hypotheses (corpus 1.0.0) and four annotated fixtures.
It delivered zero edits in three model attempts; all three fell back.
It retained 4/4 annotated names and 4/4 annotated numbers, but that is
fallback evidence, not retention on approved edits. Attempted cleanup
latency was 0.645 ms p50, 281.730 ms p95 and 312.962 ms max. The eval
process baseline footprint was 1,125,764,544 bytes and its lifetime peak
was 1,128,861,376 bytes; these readings do not establish the app's
incremental peak or idle cost with the speech engine loaded.

### Bar for shipping

Show that cleanup improves realistic dictation over the deterministic
baseline on representative edits beyond this repeated article. Review
accepted edits against their source for usefulness and meaning; a model
approval rate is not an independent quality score. Demonstrate byte-exact
retention of protected text on accepted edits and byte-exact deterministic
output on fallback. Meet the eligible-input p95, incremental peak and
idle budgets above in the app on physical Macs before exposing any
Release control.

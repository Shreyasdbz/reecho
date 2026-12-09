# ADR 0016. Guarded local dictation cleanup

Proposed. This first slice does not include rewrite styles or apply to Studio.

## Decision

**Clean Up Text** is off by default. When enabled, it runs after **Format
Text** and before **Apply Dictionary**, using the selected app formatting
style. Turning off Format Text also skips cleanup. A snippet expansion
bypasses both stages and is delivered verbatim.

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
- Run the corpus comparison and annotated retention fixtures before
  expanding the scope. Report approved edits over model attempts, exact
  name and number retention, latency, and memory. A guard pass is not an
  independent semantic score. Verify benefit and budget on physical
  hardware before public release.

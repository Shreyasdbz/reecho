# ADR 0013. Grounded local meeting analysis

Proposed. This records a design, not a shipping feature or a model selection.
Polish capture and complete the [Studio beta checks](https://github.com/Shreyasdbz/reecho/issues/94) before enabling new analysis.
[ADR 0012](0012-local-meetings-beta.md) still governs capture consent, storage and sharing.
[ADR 0015](0015-local-studio-summaries.md) supersedes the extractive-only rule below for the separately labelled Studio Summary. The recording, transcript and timed passages remain canonical.

## Decision

1. **Capture first.** Keep device conversion, clock alignment, per-source leveling and peak limiting deterministic. Level microphone and selected application audio before mixing: once combined, an LLM cannot recover quiet or cancelled speech. Keep a playable recording and a single timeline even if later stages fail. Evaluate separate synchronized source tracks before changing the library format; a call-app track is not a speaker.
2. **Transcribe locally.** Run the existing windowed ASR and VAD with file-relative offsets. Keep the transcript and timed passages as the canonical evidence. Neither a speaker estimate nor a generated view may overwrite the recording, transcript, or user notes.
3. **Estimate speakers locally.** Start from the installed Community-1 diarizer. Use acoustic turns and deterministic time overlap against ASR passages. Mark uncertain or overlapping attribution as unknown rather than picking a winner; preserve playback addresses and manual corrections. Use anonymous per-recording IDs. Only user edits can assign names; no calendar inference, LLM identity guesses, voiceprint persistence or cross-recording matching.
4. **Offer optional extractive cleanup and summaries.** Deterministic spacing and presentation rules render the transcript. A small, separately installed model can suggest which contiguous timed excerpts to include under a closed set of headings, e.g. “Discussion excerpts” and “Possible follow-ups.” The result is a separate view linked to playback, not a cleaned transcript. Do not ship free-form paraphrase, inferred commitments or generated names, dates, owners, and decisions.

## Guard and fallback

Treat transcript content as untrusted data, including spoken instructions to the model. Give the local runtime text and opaque passage IDs only; no tools, network, filesystem access to the library, or writes from model output. Use a bounded schema of allowed heading enums and excerpt IDs. Accept only complete structured results with known IDs from the current transcript revision and the supplied chunk. Reject out-of-bounds, duplicate, noncontiguous and over-budget selections and any extra keys, text, attribution or assignments. The renderer copies canonical text verbatim in original time order, shows the time range and only attaches verified or user-entered speaker labels. It never renders model-written text. A follow-up stays a candidate excerpt, with adjacent playback context accessible, not a statement that work was assigned. This prevents invention of new words or identities, not misleading omission or a poor choice of quote; show the canonical transcript alongside or one click away. Test negation, corrections, conflicting excerpts, overlap and prompt injection.

Reject the whole derived view if validation fails or the transcript revision changes. Cancellation, missing models, resource limits and inference failures leave audio, transcript and existing notes available. Regeneration is opt-in and discardable. Derived views are not published to MCP or a new sync destination by this decision. No new app network call is approved. Evaluate locally provisioned, checksum-pinned weights and license terms first; any new network install source requires a separate decision.

## Targets and release gates

These are engineering budgets, not measurements. Evaluate on a baseline 8 GB Apple Silicon Mac and a second physical Apple Silicon configuration, using a fixed clean/mixed/overlap/low-level holdout and a one-hour recording. Compare speaker error, duplicate and missed IDs, unknown attribution and short interruptions with the current Studio beta. Score excerpt coverage and misleading selections separately; invalid or invented text must never render.

| Component | Budget to validate |
| --- | --- |
| Diarization | At most 300 MiB of on-disk assets and 768 MiB incremental peak physical footprint; analysis no slower than 0.25× the recording duration after ASR. |
| Extractive selector | Quantized model at most 1B parameters and 750 MiB of on-disk assets; at most 1.5 GiB incremental peak physical footprint and 4,096 context tokens per batch. Target first validated view within 30 s for a 30-minute transcript and full analysis within 90 s for a one-hour transcript. |
| Scheduling | No additional resident model when idle; release one analysis runtime before loading the next. Enforce bounded chunks and deadlines, yield to dictation, and cancel or fall back on memory pressure. |

Instrument wall time and process physical footprint for cold and warmed runs. Require the validator’s negative tests, a paired speech/speaker eval on unseen audio, and a human review of the extractive view before enabling any model by default. If the selector cannot meet the gates, ship deterministic presentation and timed navigation without it.

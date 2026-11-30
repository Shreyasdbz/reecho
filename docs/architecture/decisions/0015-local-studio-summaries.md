# ADR 0015. Local Studio summaries

Accepted for the Apple provider. [ADR 0013](0013-grounded-local-meeting-analysis.md) still governs evidence and speaker attribution.

## Decision

Use Apple's on-device `SystemLanguageModel` when its Foundation Models availability reports ready on macOS 26 or later. Core accepts ordered providers; no additional provider is installed or fetched by this change. Start summarizing asynchronously after saving a new, nonempty transcript when **Automatic summaries** is on (the default). Turning it off cancels automatic work; on-demand generation remains available when a model is ready. An unsupported Mac, disabled Apple Intelligence or a model still getting ready does not delay saving or change the transcript.

Follow ADR 0013's extractive guard. The overview, key points, and possible actions and decisions are canonical excerpts, not paraphrased assertions. The model sees bounded groups of transcript excerpts and opaque IDs, without names from metadata, file access, tools or a network connection. Guided generation returns only arrays of IDs. Core maps across the transcript and reduces pairs of candidate sets until one bounded result remains. Invalid and duplicate choices are dropped; at most one overview excerpt, three key points and, for meetings, two excerpts per possible-follow-up section are shown. Timestamps come from matching saved passages, never from the model. A real quote can still be incomplete or misleading out of context; use the transcript and playback as the evidence.

Store a versioned `summary.json` beside the saved recording with the provider ID, generation date, source fingerprint and selected IDs. Resolve displayed text from the current transcript at read time. Reject stale results, and compare the source and existing sidecar before publishing a replacement. Hide collapses the generated view in the reader; Delete removes only the sidecar. The selected library already determines sync. Summaries are not added to assistant sharing, transcript exports, or notes.

## Verification and follow-up

Core tests use a fake provider for the map/reduce and validation paths and real library files for the sidecar lifecycle. The Mac app also builds for older supported macOS versions with runtime availability gates. Test output quality, context limits and resource use on a physical Apple Intelligence–eligible Mac; the debug fixture exercises reader states, not inference. No quality or performance results are reported.

### Downloadable provider

The provider slot does not authorize a model download. A separate implementation must document the chosen model and runtime license, pin the artifact URL/revision and SHA-256, and require an explicit install with visible size, cancellation and deletion. Never install automatically. Inference must remain local and follow the same ID-only validation.

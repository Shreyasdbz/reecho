# ADR 0015. Local Studio summaries

Accepted. [ADR 0013](0013-grounded-local-meeting-analysis.md) still governs evidence and speaker attribution.

## Decision

Prefer Apple's on-device `SystemLanguageModel` when its Foundation Models availability reports ready on macOS 26 or later. Otherwise use the explicitly installed and verified local model on native Apple silicon, if present. Start summarizing asynchronously after **Stop & Save** produces a new, nonempty transcript and any speaker detection settles, when **Automatic summaries** is on (the default). Turning it off cancels automatic work; on-demand generation remains available when a model is ready. An unavailable model does not delay saving or change the transcript.

Follow ADR 0013's extractive guard. The overview, key points, and possible actions and decisions are canonical excerpts, not paraphrased assertions. The model sees bounded groups of transcript excerpts and opaque IDs, without names from metadata, file access, tools or a network connection. Guided generation returns only arrays of IDs. Core maps across the transcript and reduces pairs of candidate sets until one bounded result remains. Invalid and duplicate choices are dropped; at most one overview excerpt, three key points and, for meetings, two excerpts per possible-follow-up section are shown. Timestamps come from matching saved passages, never from the model. A real quote can still be incomplete or misleading out of context; use the transcript and playback as the evidence.

Store a versioned `summary.json` beside the saved recording with the provider ID, generation date, source fingerprint and selected IDs. Resolve displayed text from the current transcript at read time. Reject stale results, and compare the source and existing sidecar before publishing a replacement. Hide collapses the generated view in the reader; Delete removes only the sidecar. The selected library already determines sync. Summaries are not added to assistant sharing, transcript exports, or notes.

## Verification and follow-up

Core tests use a fake provider for the map/reduce and validation paths and real library files for the sidecar lifecycle. The Mac app also builds for older supported macOS versions with runtime availability gates. Test output quality, context limits and resource use on a physical Apple Intelligence–eligible Mac; the debug fixture exercises reader states, not inference. No quality or performance results are reported.

### Downloadable provider

| Pin | Value |
|---|---|
| Model and license | Qwen2.5-1.5B-Instruct, Apache-2.0; official Q4_K_M GGUF, no local conversion |
| Source | [Hugging Face, revision `91cad51170dc346986eccefdc2dd33a9da36ead9`](https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/tree/91cad51170dc346986eccefdc2dd33a9da36ead9) |
| File and size | `qwen2.5-1.5b-instruct-q4_k_m.gguf`, 1,117,320,736 bytes (1.12 GB) |
| SHA-256 | `6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e` |
| Runtime | [llama.cpp b9500](https://github.com/ggml-org/llama.cpp/releases/tag/b9500), MIT, prebuilt SwiftPM XCFramework with pinned SHA-256 in `packages/ReechoLlama/Package.swift` |

MLX Swift is a native Apple silicon option, but would require its Swift/Metal stack and an MLX-compatible artifact rather than the official single quantized GGUF. The llama.cpp C API consumes the GGUF directly and offers GBNF constraints on JSON generation without a separate model service or parser dependency. The prebuilt archive is approximately 200 MB at build time (multiple architectures and platforms); only its macOS framework is linked. The app uses the native ARM runtime, bounds the context and output, and validates selected IDs through the same Core code as Apple's provider.

The only new runtime network use is the user-initiated model download from `huggingface.co`, with HTTPS redirects to Hugging Face file hosts. The request carries no transcript, notes or recording data. Download uses the same bounded, resumable transport as speech models and verifies the pinned file before use. Startup checks the local file without networking; a missing or damaged file never triggers a repair download automatically. The Models page shows size, progress, cancellation and removal (including retained partial downloads). Deleting the model does not delete saved summaries. The network is not used for inference.

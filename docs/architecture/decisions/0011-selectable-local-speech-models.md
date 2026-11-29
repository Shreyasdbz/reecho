# ADR 0011. Selectable local speech models

Accepted 2026-11-28. Extends [ADR 0004](0004-parakeet-v3-through-fluidaudio.md).

Existing installations start with Balanced, the same Parakeet v3 graph and
model files as before. Models lets the user inspect a profile, its language
coverage, source, revision and disk size before downloading it. Preparation
must succeed before the active preference changes. A failed download leaves
the previous engine available. An utterance keeps its engine while it runs.

Fast reuses the verified Parakeet v3 weights with an alternative Core ML
GPU encoder configuration. Accurate uses multilingual Whisper large-v3-turbo
through whisper.cpp. A pinned Silero VAD checks for speech before decoding
to reduce spurious output on background sound. Profiles express a choice of recognizer.
Language coverage and errors vary by recording. Use the same versioned corpus,
preprocessing, formatter and machine to compare them. Keep the existing
Balanced baseline as the release reference. The [profile comparison](../../../packages/ReechoEvals/Reports/speech-profiles.md) includes subgroup results and warm pipeline latency for each choice.

Model weights go through the checksum-pinned ModelStore download path in
ADR 0004. Reecho sends no audio with those requests. The macOS build links
the upstream whisper.cpp b5907 Apple framework. SwiftPM checks its binary
artifact digest at build time. The runtime and model notices ship in the app.
The model revisions and per-file digests are in the engine package.

[Silero VAD conversion](https://huggingface.co/ggml-org/whisper-vad/tree/9ffd54a1e1ee413ddf265af9913beaf518d1639b) ·
[Whisper model and licence](https://huggingface.co/ggerganov/whisper.cpp/tree/5359861c739e955e79d9a303bcbc70fb988958b1) ·
[whisper.cpp release](https://github.com/ggml-org/whisper.cpp/releases/tag/b5907)

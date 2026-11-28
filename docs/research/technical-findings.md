# Technical findings

Status: first pass, 2026-11-27. Lessons from public sources that shape Reecho's
design. Benchmarks quoted here were run by others on their hardware; we
reproduce them in our own eval suite before relying on them.

## 1. Speech models on Apple Silicon

| Source | Hardware | Parakeet TDT v3 (Core ML) | Whisper large-v3-turbo |
| --- | --- | --- | --- |
| [Sayburst](https://sayburst.com/benchmarks) | M4 Max | 0.46% WER (LibriSpeech clean subset), 82 ms median, +186 MB RAM | 0.83% WER, 320 ms, +564 MB (whisper.cpp) |
| [VocAI](https://vocai.net/blog/parakeet-vs-whisper-mac-benchmark-2026/) | M4 Max | 2.7% English WER, 182 ms p50 (FluidAudio) | 3.8%, 1192 ms p50 (WhisperKit) |
| [Walkie](https://trywalkie.com/en/blog/local-dictation-apps) | base M4 | 0.16 s per typical clip | 2.9 s; more accurate on rare words |

Findings:

- Parakeet v3 is the faster and, on these English sets, more accurate default. It covers 25 languages; Whisper covers 99 and does better on rare words.
- Parakeet's cold load is slow (about 19 s in the Sayburst run), so the model must be kept warm or loaded at login.
- All three sources are vendors of dictation apps and used small corpora. Treat the numbers as direction, not fact.

Consequence: the engine is an interface with at least two implementations
(Parakeet, Whisper) from day one, which is also what the user-editable pipeline
requires.

## 2. Personal vocabulary

| Mechanism | How it works | Limits |
| --- | --- | --- |
| Whisper `initial_prompt` | Terms injected as prior transcript | Hard cap of about 224 tokens; too many terms cause the model to hallucinate the glossary ([notes](https://github.com/danielrosehill/Live-Typing-UX-Research/blob/main/ideas/custom-vocabulary-in-stt.md)) |
| CTC keyword spotting beside Parakeet TDT | A second small CTC encoder scores dictionary terms per frame; matches rescore the transcript ([FluidAudio docs](https://docs.fluidinference.com/asr/custom-vocabulary)) | Batch mode only, not streaming. A FluidAudio bug made boosting a silent no-op for terms without token ids ([#851](https://github.com/FluidInference/FluidAudio/issues/851)) |
| Text replacement after ASR | Find and replace, optionally phonetic | Cannot recover a word the model heard as something unrelated; causes false substitutions |
| LLM rewrite with dictionary in prompt | Small LLM corrects near-misses | Adds latency; low precision |

Findings:

- Biasing is a tilt, not a teach: it helps when the audio could plausibly be the word.
- Wispr reports recall dropping as the dictionary grows, and measures false substitutions separately (see `competitive-landscape.md`).

Consequence: vocabulary is a layered stage (retrieve a relevant subset, bias the
decoder, then a guarded replacement pass), and it ships with an eval that
reports both recall and false-flip rate. A boosting stage that silently does
nothing must fail a test.

The detailed research, the measurement of FluidAudio's CTC rescoring on our
corpus and what a plain word list can do are in
[`personal-vocabulary.md`](personal-vocabulary.md); the decision is ADR 0007.

## 3. Text insertion

This is where existing apps fail most.

| Method | Behaviour | Failure modes |
| --- | --- | --- |
| Pasteboard plus synthetic Cmd+V | Fast for any length; works in most apps | Race: the previous clipboard is restored before the target app reads it, so old clipboard content is pasted ([Handy #502](https://github.com/cjpais/Handy/issues/502)). Pollutes clipboard managers. Breaks on non-QWERTY layouts ([Handy #97](https://github.com/cjpais/handy/issues/97)) |
| Accessibility: set selected text on the focused element | No clipboard, no key events | Many apps (Electron, terminals, some web views) do not implement it correctly |
| Synthetic Unicode key events (`CGEventKeyboardSetUnicodeString`) | Works in nearly any app that takes keyboard input | About 3 ms per character ([mac-type-string](https://github.com/bgolinvaux/mac-type-string)); fails silently without Accessibility permission |

Consequence: insertion is a strategy chain chosen per target app, with
verification where the app exposes its text, a fallback, and a guarantee that
the transcript is never lost (history plus an explicit "paste last" action).
Clipboard restore waits on evidence that the paste was consumed, not a timer.
The system must detect secure input fields and lost permissions and say so.

## 4. Audio capture, silence and noise

- Whisper-family models invent text on silence. Apps trim with Silero VAD and filter known hallucination strings ([WhisperDictation](https://github.com/sam-pop/WhisperDictation)).
- VAD-based cutting can truncate speech after a 3 to 4 second pause ([Handy #2522](https://github.com/cjpais/Handy/issues)). For push-to-talk, VAD should trim edges and gate empty recordings, not decide where the utterance ends.
- macOS voice processing (echo cancellation, voice isolation) cannot be combined with a Core Audio process tap for system audio ([Oats](https://github.com/yuvrajadhikari/oats)); this matters for meeting notes, not dictation.
- Wispr's robustness comes from the model, not a separate denoiser (see `competitive-landscape.md`). Whether a denoiser helps or hurts a given ASR model is an eval question, so denoising is an optional pipeline stage, off until measured.

## 5. Hotkeys and permissions

- The `fn`/Globe key only reports from Apple keyboards ([Handy README](https://github.com/cjpais/handy/)). A standard-modifier fallback is required.
- OS updates can revoke or change what Accessibility grants cover ([VoiceInk #1089](https://github.com/Beingpax/VoiceInk/issues/1089)). Permission state is checked continuously and surfaced, not assumed.
- A crash in the transcription path must not kill the hotkey listener (Handy issue list). The listener is isolated from the pipeline.

## 6. LLM cleanup

- Reported end-to-end latency with a local 3B model: about 800 ms p50 per sentence; under 500 ms with cleanup off or a fine-tuned 1B model ([HN](https://news.ycombinator.com/item?id=46824361)).
- Small models hallucinate long unrelated output or echo few-shot examples; the same authors fall back to the raw transcript when that is detected.
- Deterministic tasks (numbers, emails, acronyms, filler removal) do not need an LLM.

Consequence: formatting is rules first, LLM optional, with a guard that compares
the LLM output to the transcript and falls back to the raw text. Memory cost of
a resident LLM (several GB) conflicts with "lightweight", so it is opt-in.

## 7. Meeting notes

Local projects capture the far end with a Core Audio process tap and the user
with a separate microphone stream; the two streams give speaker labels without a
bot joining ([Oats](https://github.com/yuvrajadhikari/oats),
[Echo](https://github.com/drobotmax/echo)). Diarization of the far end is
available on-device through FluidAudio.

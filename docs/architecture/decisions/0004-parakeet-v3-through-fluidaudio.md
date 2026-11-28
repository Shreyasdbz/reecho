# ADR 0004: Parakeet TDT v3 through FluidAudio, model downloaded and verified by Reecho

Status: accepted, 2026-11-27

## Context

The default speech engine is Parakeet v3 on Core ML (architecture overview). It
has to sit behind the `SpeechEngine` protocol, stay loaded, and get its model
files from the network on first use, which is the only network access ADR 0003
allows. Dependencies must be compatible with Apache-2.0 (ADR 0002).

Options considered for running the model:

- Write the Core ML inference and the TDT decoder ourselves. No dependency, but
  it duplicates a decoder that already exists and is tested elsewhere.
- FluidAudio (Apache-2.0), a Swift package that runs the Core ML conversion of
  Parakeet TDT v3.
- WhisperKit or whisper.cpp. Different model; kept for the later Whisper engine.

## Decision

- **Engine.** `ParakeetEngine` in the separate package `packages/ReechoParakeet`
  implements `SpeechEngine`. `ReechoCore` and `ReechoEvals` do not depend on
  it, so their tests build and run without the model runtime. Only the app and
  the opt-in eval tool link it.
- **Dependency.** [FluidAudio](https://github.com/FluidInference/FluidAudio),
  Apache-2.0, pinned to exactly `0.15.5` (`Package.swift` and the committed
  `Package.resolved`). It has no dependencies of its own. Its vendored code is
  fastcluster (BSD 2-clause) and VBx (Apache-2.0). We use only
  `AsrModels.loadLocal` and `AsrManager.transcribe`.
- **Why 0.15.5 and not the newest release.** From 0.15.6 on, the FluidAudio
  library target bundles a text-to-speech lexicon generated from eSpeak NG
  (GPL-3.0-or-later; see FluidAudio's
  `ThirdPartyLicenses/LuxTtsEnglishG2P-LICENSE.md`). Those files would be copied
  into the Reecho app bundle. 0.15.5 is the last release whose library target
  ships no resources. Moving to a newer release requires a way to leave those
  files out and a new look at its licence files.
- **Model.** The Core ML conversion
  [`FluidInference/parakeet-tdt-0.6b-v3-coreml`](https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml)
  (CC BY 4.0, converted from NVIDIA's `parakeet-tdt-0.6b-v3`), pinned to
  revision `7dd20fe6b1797d35f5e3307e8b1732d9a178edfe`: 21 files, 483,105,645
  bytes. The app must credit the model where it lists licences.
- **Download.** Reecho downloads the files itself with `ModelStore` and
  `URLSessionModelTransport`; FluidAudio's downloader is never called (the
  engine only loads from a local directory).
  - Files go to `~/Library/Application Support/Reecho/Models/<model id>/`,
    never into the app bundle or the repository.
  - `ParakeetModel.manifest` lists every file with its byte count and SHA-256.
    A file is used only after both match. The hashes were computed from a
    download of the pinned revision and equal the repository's LFS object ids.
  - A download is written to `<file>.partial` and resumed with an HTTP `Range`
    request. Each file is tried up to 4 times with exponential backoff. A file
    that fails verification is deleted and fetched again.
  - Every launch re-verifies the files before loading them; a damaged file is
    replaced.
  - Failure is a `ModelStoreError` with display text; the app shows it with a
    retry item and the partial download is kept for the retry.
- **Network hosts.** These are the only hosts the app contacts, and only to
  fetch the files in the manifest:
  - `huggingface.co` (every request starts here, HTTPS).
  - Hugging Face's CDN hosts under `hf.co` that it redirects large files to
    (observed from this project's machine: `us.aws.cdn.hf.co`; the host
    depends on region).
  The transport enforces this: a redirect is followed only over HTTPS and only
  to `huggingface.co`, `hf.co` or their subdomains, and a response larger than
  the pinned file size is cut off.
  No audio, text, identifiers or telemetry are sent. The session is ephemeral
  (no cookies, no cache).
- **Warm engine.** The app calls `prepare()` at launch. `ParakeetEngine` loads
  the Core ML models once, runs one inference on silence, and keeps the models
  in memory until `unload()`.
- **Silence.** `SpeechEngineStage` does not call the engine for a payload
  without audio and returns no text; `ParakeetEngine.transcribe` also returns
  no text for empty input.

## Consequences

- First launch needs a network connection and about 483 MB of disk. Without a
  connection the app shows the error and dictation cannot transcribe.
- The model revision, the hashes and the FluidAudio version move together and
  only by a reviewed change to `ParakeetModel.swift` and `Package.swift`.
- CI builds FluidAudio (for the app and the `ReechoParakeet` tests) but never
  downloads the model. Tests that need it run only with `REECHO_REAL_MODEL=1`.
- Accuracy and latency are in
  `packages/ReechoEvals/Reports/transcription-parakeet-v3.md` (model on disk)
  and `transcription-parakeet-v3-first-run.md` (including the download).
  Those two used an ad-hoc corpus of 11 recordings; the versioned corpus and
  the Tier 0 baseline are in `packages/ReechoEvals/Reports/tier0-baseline.md`,
  which supersedes their accuracy and latency numbers.
- The idle memory target in the overview (under 400 MB with the engine loaded)
  is not met: `footprint` showed 504 MB for the debug app 15 s after launch
  with the model loaded, on an Apple M4 Pro (Virtual) with macOS 26.6.2. This
  is a single manual reading, not an eval, and is open work.
- A Whisper engine is another `SpeechEngine` in its own package, with its own
  manifest and ADR.

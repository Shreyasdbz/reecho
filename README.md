# Reecho

Hold a shortcut, speak, and release to put the transcript at your cursor. Reecho runs in the macOS menu bar and transcribes on your Mac.

**[Download Reecho for Mac](https://reecho-production.up.railway.app/) · [GitHub releases and checksums](https://github.com/Shreyasdbz/reecho/releases)**

## First dictation

On macOS 14 or later, unzip the download, move Reecho to Applications, and open it. Setup walks you through microphone and Accessibility permissions and downloads the speech model. Click in a text field, hold the dictation shortcut, say a sentence, and release. The Quick Guide includes a practice field.

Use Keys to change the shortcut, Dictionary for names and terms, and History to recover a transcript. In General, you can check for updates manually or schedule daily or weekly checks. The model download and software updates use the network. Audio and transcription stay local. [Privacy details](docs/PRIVACY.md)

## Build from source

On macOS, install Xcode with Swift 6 support and XcodeGen. From the repository root:

```sh
cd apps/mac
xcodegen
open Reecho.xcodeproj
```

Run the Reecho scheme on My Mac. To run the repository checks, use `scripts/ci-local.sh` from the repository root. [Testing guide](testing/README.md)

## Explore the project

- [Native macOS app](apps/mac) and [Next.js website](apps/web-gtm)
- [Core library, speech engine and evaluation tools](packages)
- [Architecture](docs/architecture/overview.md), [feature set](docs/product/feature-set.md) and [roadmap](docs/product/roadmap.md)
- [Contribution guide](CONTRIBUTING.md) and [issues](https://github.com/Shreyasdbz/reecho/issues)

## Licence and credits

Reecho source is licensed under [Apache-2.0](LICENSE). Reecho uses [FluidAudio](https://github.com/FluidInference/FluidAudio) for inference and [Sparkle](apps/mac/Reecho/Updates/Sparkle-LICENSE.txt) for software updates. The spelling dictionary includes its [licence](packages/ReechoCore/Sources/ReechoCore/Resources/english-words-LICENSE.txt).

Reecho downloads FluidInference’s Core ML conversion of NVIDIA Parakeet TDT 0.6B v3. The model is licensed under CC BY 4.0. Model provenance, the pinned revision and download verification are recorded in [ADR 0004](docs/architecture/decisions/0004-parakeet-v3-through-fluidaudio.md). The evaluation corpus lists the source and licence for each dataset in its [manifest](testing/corpus/manifest.json).

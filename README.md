<p align="center"><img src="apps/web-gtm/public/reecho-icon.png" width="84" height="84" alt="Reecho app icon"></p>

<h1 align="center">Reecho</h1>

<p align="center">Hold a key, speak, and release to put the words at your cursor.<br>On-device voice dictation for macOS 14 and later.</p>

<p align="center"><a href="https://reechovoice.com/"><strong>Download for Mac</strong></a> &nbsp;·&nbsp; <a href="https://github.com/Shreyasdbz/reecho/releases">Releases and checksums</a> &nbsp;·&nbsp; <a href="CONTRIBUTING.md">Contribute</a></p>

<p align="center"><img src="docs/images/dictating-in-code.webp" width="640" alt="A staged VS Code desktop after dictation. The comment appears at the caret, the Reecho menu-bar glyph is at the top right, and the native pill shows a checkmark below the editor."></p>

The [Mac dictation guide](https://reechovoice.com/guide/)
covers setup, hands-free recording and recovering text.

## Your first dictation

1. Unzip Reecho, move it to Applications, and open it. Setup walks you through microphone and Accessibility permissions and downloads the speech model.
2. Click into a text field. Hold **fn** (or **Control–Option**), speak, and release. The pill shows when Reecho is listening and when the text has landed.
3. For a longer thought, double-press the shortcut to lock recording hands-free. Press it again to finish. **Escape** cancels.

Choose **Open Reecho** from the menu bar, then select **Quick Guide** in the sidebar to practice. You can change the shortcut in **Keys**.

<details>
<summary>See the Quick Guide in Reecho</summary>

<img src="docs/images/quick-guide.webp" width="720" alt="The Quick Guide window with a practice field, the cancel and paste-last shortcuts, and a link to Keys.">

</details>

| When you want to… | In Reecho |
| --- | --- |
| Spell a name or term your way | Add a spelling, sounds-like example or replacement in **Dictionary**, or choose **Add Word to Dictionary** on a History transcript. |
| Use the same words in another app | Press **Control–Command–V** to paste your last transcript. Search or filter older entries in **History**, then copy or re-insert a selected transcript. |
| Dictate offline | Download the model once during setup. Ordinary dictation audio is discarded after transcription. Set how long to keep text in the **History Actions** menu. |
| Update the app | Open **General** to check now, schedule daily or weekly checks, or enable automatic installation. |

Speech recognition runs on your Mac. Reecho connects to download models and check for updates. Choosing a synced Studio library also allows its provider to copy saved files. [Privacy details](docs/PRIVACY.md)

## Voice memos and speech profiles

In the main window, press **Command–K** to jump to a page or start a recording, or
**Command–1**, **Command–2** or **Command–3** for Studio, History or Dictionary.
Choose **Find a Setting** in **General** to find a specific control.

Open **Studio** and choose **Memo** or **Meeting**. The recording bar stays
available while you browse the library or switch pages. Find a recording with
**Command–F**, then replay its audio or share a copy of its transcript. Change
the Studio library in **Storage** to save memos on this Mac,
in iCloud Drive or in a chosen folder. Open the same iCloud Drive library on
another Mac to see its downloaded memos. Dictionary sync is opt-in for each library. **Models** offers Fast, Balanced
and Accurate speech profiles, with the model and download size shown before
you apply a change.

The [Studio meetings beta](docs/product/studio-meetings.md) records a room or a headphone call, estimates speaker turns locally, and highlights the transcript during playback. Give a speaker a name in Studio to use it throughout that recording and its shared transcript. Live call audio requires macOS 15 or later.

<img src="apps/web-gtm/public/interface/studio-0.5.0.webp" width="720" alt="Studio’s Memo and Meeting cards above a searchable library and a saved transcript.">

## Build from source

On a Mac with Xcode 26 or later and XcodeGen installed, run these commands from the repository root.

```sh
cd apps/mac
xcodegen
open Reecho.xcodeproj
```

Run the **Reecho** scheme on **My Mac**. For local builds, permission troubleshooting and controls for previewing pill states, see the [Mac development guide](apps/mac/README.md).

## Find your way around

| Directory | What you’ll find |
| --- | --- |
| [apps/mac](apps/mac) | The macOS menu bar app, settings, permission prompts and insertion at the cursor |
| [packages/ReechoCore](packages/ReechoCore) | Dictation state, pipeline stages, dictionary, formatting and insertion strategies |
| [packages/ReechoParakeet](packages/ReechoParakeet) | The on-device speech engine and model verification |
| [packages/ReechoEvals](packages/ReechoEvals) and [testing](testing) | Speech quality, latency, insertion and user-journey checks |
| [apps/web-gtm](apps/web-gtm) | The Next.js homepage, scroll examples and release download |
| [docs](docs) | Product scope, architecture, design and distribution |

Start with the [contributor guide](CONTRIBUTING.md) for extension points and tests. The [roadmap](docs/product/roadmap.md) explains current priorities. [Open an issue](https://github.com/Shreyasdbz/reecho/issues/new/choose) for bugs and ideas, or [report a vulnerability privately](SECURITY.md).

## Licence and credits

Reecho source is licensed under [Apache-2.0](LICENSE). Reecho uses [FluidAudio](https://github.com/FluidInference/FluidAudio) for inference and [Sparkle](apps/mac/Reecho/Updates/Sparkle-LICENSE.txt) for software updates. The spelling dictionary includes its [licence](packages/ReechoCore/Sources/ReechoCore/Resources/english-words-LICENSE.txt).

Reecho downloads FluidInference’s Core ML conversion of NVIDIA Parakeet TDT 0.6B v3. The model is licensed under CC BY 4.0. Model provenance, the pinned revision and download verification are recorded in [ADR 0004](docs/architecture/decisions/0004-parakeet-v3-through-fluidaudio.md). Accurate uses the OpenAI Whisper model and Silero VAD through whisper.cpp. MIT notices are bundled with the app. Studio speaker detection uses Fluid Inference’s Core ML conversions of pyannote Community-1, WeSpeaker and BUT Speech@FIT clustering parameters under CC BY 4.0. See the [model attribution](apps/mac/Reecho/ModelLicences/Speaker-Models-NOTICE.txt). The evaluation corpus lists the source and licence for each dataset in its [manifest](testing/corpus/manifest.json).

# Competitive landscape

Status: first pass, 2026-11-27. Based on vendor pages, public issue trackers and
third-party reviews; nothing here was measured by us yet. Several sources are
written by competitors and are marked as such.

## 1. Wispr Flow (the reference product)

### What it is

A cloud dictation product for Mac, Windows, iOS and Android. Hold a key, speak,
and formatted text lands at the cursor. Pro is $12/month billed annually or
$15 monthly; the free plan allows 2,000 words per week on desktop
([Kevin Welter](https://kevinwelter.com/en/blog/wispr-flow-alternativen)).

### How it gets its quality

From Wispr's own engineering posts
([technical challenges](https://wisprflow.ai/post/technical-challenges),
[Canto](https://wisprflow.ai/canto), [Canto-2](https://wisprflow.ai/canto-2)):

| Lever | What Wispr does | What it means for a local product |
| --- | --- | --- |
| Latency budget | Text within 700 ms of end of speech: under 200 ms ASR, under 200 ms LLM, up to 200 ms network | We have no network leg, so the whole budget goes to ASR and formatting |
| Own speech model | "Canto" models, fine-tuned then trained with reinforcement learning (GRPO) on real dictation audio, including hard recording conditions | We cannot train at that scale; we pick the best open model and win on pipeline and personalization |
| Context-conditioned ASR | The model is conditioned on app context (for example file and directory names while coding) and the personal dictionary | Needs a vocabulary-biasing stage, not only post-hoc find and replace |
| Selective use of context | Trained with distractor terms so a dictionary entry ("Paige") does not replace a similar word ("page"). Reported as recall vs "false-flip rate": Canto-2 recovers 69% of hard terms at a 3.75% false-flip rate | We must measure both recall and false flips in our evals; boosting alone over-inserts |
| Dictionary size | Recall falls as the dictionary grows (hard-term recall 69% to 54% at 1,000 entries) | Retrieve a small relevant subset per utterance instead of passing the whole dictionary |
| Learning from corrections | Captures the user's edits after insertion and learns not to repeat the mistake | Feasible locally: watch the inserted text for edits and propose dictionary entries |
| Personal formatting style | LLM formatting tuned to the user's token-level style per context | Per-app style profiles with a small local LLM, measured for precision |
| Quiet speech | Whispered and low-volume speech is an explicit target | Needs gain control and evals on quiet audio |

Wispr does not publish a noise-cancellation component. Their stated approach is
training the speech model on audio from real, noisy conditions rather than
cleaning the audio first.

### Where it fails

| Problem | Evidence |
| --- | --- |
| No offline mode; audio always leaves the device | Wispr data-controls page, as summarized by [Fieldnotes](https://fieldnotes-guide.com/en/wispr-flow-review) |
| Outages and latency incidents | StatusGator counted 75+ outages since Dec 2025, including a roughly 6-day capacity incident ending 2026-06-08 ([Voibe, a competitor](https://www.getvoibe.com/resources/is-wispr-flow-reliable/)) |
| Felt latency of 1 to 2 seconds despite the 700 ms target | [Spokenly, a competitor](https://spokenly.app/blog/wispr-flow-review) |
| Context awareness reads the screen; a 2025 controversy over screenshots sent to the cloud and a banned user | [Willow, a competitor](https://willowvoice.com/blog/wispr-flow-worth-it-review), [Voibe](https://www.getvoibe.com/resources/wispr-flow-review/) |
| Model training on user data is on by default for Free and Pro | [Fieldnotes](https://fieldnotes-guide.com/en/wispr-flow-review) |
| Heavy on Windows: about 800 MB RAM and 8% CPU idle | [Willow](https://willowvoice.com/blog/wispr-flow-worth-it-review) |
| Subscription pricing | see above |

## 2. Local and open-source alternatives

| App | Licence | Platform | Engines | Notable gaps and faults |
| --- | --- | --- | --- | --- |
| [Handy](https://github.com/cjpais/Handy) | MIT | macOS, Windows, Linux | Whisper, Parakeet V3 | One job only. Open critical bug where the previous clipboard is pasted instead of the transcription ([#502](https://github.com/cjpais/Handy/issues/502)); hotkey can die after a coordinator panic |
| [VoiceInk](https://github.com/Beingpax/VoiceInk) | GPL-3.0 | macOS 14.4+, Apple Silicon | Whisper, Parakeet, others | Clipboard interference, repeated transcriptions, delays ([#1084](https://github.com/Beingpax/VoiceInk/issues/1084)); click sounds on insert ([#933](https://github.com/Beingpax/VoiceInk/issues/933)) |
| [OpenWhispr](https://github.com/OpenWhispr/openwhispr) | see repo | macOS, Windows, Linux (Electron) | Whisper, Parakeet | Clipboard setting ignored ([#641](https://github.com/OpenWhispr/openwhispr/issues/641)); paste silently fails for long text on Windows ([#829](https://github.com/OpenWhispr/openwhispr/issues/829)) |
| Superwhisper | closed | macOS, Windows, iOS, Android | Whisper, cloud | Subscription for the good parts; configuration-heavy |
| MacWhisper | closed | macOS | Whisper, Parakeet | File and meeting transcription first, dictation second |
| Spokenly, Walkie, Voibe, Willow | closed | varies | Whisper, Parakeet, cloud | Closed source; cloud modes |

Comparison tables: [Walkie](https://trywalkie.com/en/blog/local-dictation-apps),
[Reveneau, 26 open-source projects](https://reveneau.com/open-source/alternatives-to/wispr-flow).

The pattern across the open-source set: nearly all wrap the same two model
families (Whisper, Parakeet), so the model is not the differentiator. They fail
on the parts around the model: text insertion, clipboard handling, hotkeys,
permissions after OS updates, and personalization that is only find-and-replace.

## 3. SWOT for Reecho

| | |
| --- | --- |
| **Strengths** | Fully local: no outages, no network latency, no audio leaving the device. Open source, auditable. No subscription for the core. User-editable model pipeline. |
| **Weaknesses** | No proprietary speech model and no training flywheel. Quality depends on the user's hardware. Small local LLMs are less precise at formatting than cloud models. Single maintainer. Starts with macOS only. |
| **Opportunities** | Privacy-constrained users (legal, medical, corporate) that Wispr cannot serve. Reliability as a feature: insertion that never loses text. Correction learning and context biasing done locally, which no open-source app does well. Local meeting notes without a bot. |
| **Threats** | Apple improving built-in dictation. Wispr or Superwhisper shipping an offline mode. A crowded field of look-alike apps. macOS permission changes breaking hotkeys and insertion. Model licences changing. |

## 4. Positioning

Reecho competes on three things the alternatives handle poorly: insertion that
is correct every time, personalization that measurably recovers the user's own
words without false substitutions, and a pipeline the user can inspect and
change. It does not try to out-train Wispr's speech model.

# Design system

How Reecho looks, reads, moves, sounds and feels.

Reecho is built to look like part of macOS. Its windows are made of system
controls, system colours, system materials and system text styles, laid out by
the system. Reecho adds one thing of its own, an accent colour, the way Notes
has yellow and Voice Memos red. What the system does not provide is defined
once in code and described here:

- `packages/ReechoCore/Sources/ReechoCore/Design/DesignTokens.swift`: the
  accent, the pill's colours and shadow, spacing, motion.
- `Interface/Sounds.swift` and `Interface/Haptics.swift`: sound and haptics.
- `apps/mac/Reecho/Design/Theme.swift`: turns the tokens into SwiftUI values.
- Tests: `DesignTokensTests`, `SoundsTests`, `SettingsTests`.

When a value changes in code, change it here.

## Principles

- **System first.** Use the standard control, colour, material, text style and
  spacing. Write a custom view only where macOS has none (the pill).
- **One accent.** The accent is the app's identity. The system applies it to
  selection, switches, sliders, the default button and links. Nothing else is
  coloured.
- **Few words.** See [Writing](#writing).
- **Original.** The floating pill and sidebar window follow conventions shared
  by Mac dictation utilities (see [`pill-motion-sound.md`](pill-motion-sound.md)
  for sources). The icon, glyphs, sounds and wording are Reecho's own.

## What comes from the system

| Part | Used |
| --- | --- |
| Main window | `NavigationSplitView`: source-list sidebar, unified toolbar, page title in the title bar |
| Settings pages | `Form` with `.formStyle(.grouped)`: `Toggle`, `Picker`, `Slider`, `LabeledContent`, section footers |
| Onboarding | Standard window and controls, with a numbered step indicator, SF Symbols and a one-time accent check after practice |
| Dictionary | `Table`, `.searchable`, toolbar items, context menu, a grouped `Form` in a sheet, the system's open and save panels |
| History | Inset `List`, `.searchable`, toolbar items, context menu, `confirmationDialog` |
| Empty states | `ContentUnavailableView` |
| Menu bar | A standard menu (`MenuBarExtra`, menu style) with template glyphs |
| Buttons | The default bordered style; the default action is tinted by the system |
| Colour | `.primary`, `.secondary`, `.tint`, `.separator`, `.red` for failures; window and sidebar backgrounds and materials are the system's |
| Type | Text styles only: `.title`, `.headline`, `.body`, `.callout`, `.caption`. No font sizes |
| Symbols | SF Symbols |
| Spacing | Forms, lists and toolbars keep their own. `Spacing` (2, 4, 8, 12, 16, 24, 32, 48) is for the pill and the setup window |
| Appearance | Follows the system: light, dark, Increase Contrast, Reduce Transparency. There is no in-app appearance setting |

Rule for views: no literal colour and no font size. Windows have no custom
backgrounds, borders, corner radii or shadows.

## Accent

A deep violet-maroon, set as the app's accent colour (`AccentColor` in the
asset catalog, `Palette.accent` in code).

| Appearance | Value | Increase Contrast |
| --- | --- | --- |
| Light | `#8A2C67` | `#6B1D4F` |
| Dark | `#C76AA6` | `#E3A3CB` |

### How it was chosen

An accent is drawn two ways: as text on a window (links, borderless buttons)
and as a fill under white content (the selected sidebar row, a switch that is
on, the default button). Candidates were measured for both with the WCAG 2
contrast ratio, against the window backgrounds macOS uses, and compared with
the system's own purple and pink. Ratios computed by `RGBA.contrast`.

Light, on white / on the grouped-form grey `#ECECEC` / white on the colour:

| Candidate | On white | On `#ECECEC` | White on it |
| --- | --- | --- | --- |
| `#6B1D4F` | 10.97 | 9.29 | 10.97 |
| `#5C2460` aubergine | 11.19 | 9.47 | 11.19 |
| `#7B1F45` wine | 9.89 | 8.37 | 9.89 |
| `#7A2A5E` plum | 9.05 | 7.66 | 9.05 |
| **`#8A2C67`** | **7.96** | **6.74** | **7.96** |
| `#9B2C6B` berry | 7.08 | 5.99 | 7.08 |
| System purple `#AF52DE` | 4.13 | 3.50 | 4.13 |
| System pink `#FF2D55` | 3.65 | 3.09 | 3.65 |

Every candidate passes 4.5:1 both ways, so contrast does not decide the light
value. `#8A2C67` was picked by judgement: the lightest candidate that is still
a deep violet-maroon rather than a pink, so that it reads as a colour in small
controls. Only this value was looked at in the running app; the others were
compared as numbers.

Dark, on the window `#1E1E1E` / white on the colour:

| Candidate | On `#1E1E1E` | White on it |
| --- | --- | --- |
| `#8A2C67` (the light value) | 2.09 | 7.96 |
| `#A9488B` | 3.16 | 5.27 |
| `#B8559A` | 3.81 | 4.37 |
| `#C2619F` | 4.37 | 3.82 |
| **`#C76AA6`** | **4.80** | **3.48** |
| `#D993BF` | 7.05 | 2.37 |
| System purple `#BF5AF2` | 4.73 | 3.52 |
| System pink `#FF375F` | 4.73 | 3.52 |

In dark no single value passes 4.5:1 both ways. `#C76AA6` is the darkest
candidate that passes as text on the window, and its white-on-fill ratio is
that of the system's own dark accents. The tests hold these numbers:
`theAccentReadsAsTextAndAsAFill`.

The chosen pair was checked on screen in light and dark on every page of the
main window and in setup. Increase Contrast and Reduce Transparency were checked in tests
only, not on screen.

### The pill

The pill floats over other apps, so it cannot take a window's appearance. It
is one dark translucent capsule in both appearances with white content
(`Palette.pill…`), and the live mark and stop button use a lifted accent,
`#C2468F`. `thePillIsReadableOverAnyContent` checks it over white and black.
Only the pill casts a shadow of its own (`Elevation.floating`).

## Writing

Review changed copy in the running app using the [interface review](interface-review.md). It includes research, Reecho examples and pass conditions for navigation, wording, privacy and accessibility.

- **Fewer words.** A label names the setting. Add a footer only when the label
  cannot carry something the person needs to decide. Do not explain what a
  switch, a search field or a Delete button does.
- **Labels.** Sentence case for setting labels ("Open at login"), title case
  for buttons, menu items and picker values ("Show in Finder", "Hold to Talk").
  No full stop on a label. Footers are sentences.
- **Buttons are verbs.** "Download Again", "Delete All". An ellipsis only when
  the action asks for more before it happens ("Delete All…").
- **Address no one.** No "we". "You" and "your" only where the sentence needs
  them.
- **State facts.** "Audio: Transcribed in memory, then discarded." No
  reassurance, no adjectives.
- **Errors say what to do.** "Allow Reecho in Privacy & Security >
  Microphone." No apology, no blame, no exclamation mark.
- **Empty states** name what is missing in two or three words and, if there is
  one, the next step.
- **Same word for the same thing.** Dictation, transcript, speech model,
  dictation key, pill.

## Motion

`Motion(reduceMotion:)` gives three curves.

| Token | Standard | Reduce Motion | Use |
| --- | --- | --- | --- |
| `quick` | ease-out 0.14 s | ease-out 0.12 s | Hover, press, selection |
| `standard` | spring, response 0.3, damping 0.9 | ease-out 0.2 s | Page and step changes, layout |
| `expressive` | spring, response 0.34, damping 0.78 | ease-out 0.2 s | The pill changing size |

`moves` is false with Reduce Motion: nothing slides, scales or shakes; content
cross-fades. The pill's own rules (no spring, no shake, a still waveform) are in
[`pill-motion-sound.md`](pill-motion-sound.md) and derive from these tokens.
The setup check arrives on the expressive spring, without shifting or hiding
the inserted text. With Reduce Motion it appears at rest, without a scale or flash.

## Sound

Four synthesized cues, one family: the notes D and A, sine tones with a little
second and third harmonic, a 6 ms raised-cosine attack and an exponential
decay, so each starts without a click and rings out rather than stopping.
Details and timings are in [`pill-motion-sound.md`](pill-motion-sound.md). A
setting turns them off, and a volume setting (default 70%, relative to the
Mac's own volume) scales them.

## Haptics

On a Force Touch trackpad, `NSHapticFeedbackManager` gives a tap when a
dictation starts or stops (`levelChange`), when text is inserted (`alignment`)
and when something fails (`generic`). `HapticPlan` decides which, from the same
session transitions that pick the sounds. macOS only delivers a haptic while a
finger rests on the trackpad, so this mostly accompanies hands-free dictation
started from the pill. One setting turns it off; it is on by default.

## Icon and glyphs

`apps/mac/scripts/make-icon.swift` draws the menu bar glyphs and accent catalog
into `Reecho/Assets.xcassets`. Run it again after changing either:

```sh
cd apps/mac && swift scripts/make-icon.swift
```

- **App icon.** Edit `apps/mac/Reecho/AppIcon.icon` in Icon Composer. A
  seven-bar plum waveform sits on the neutral system base, with soft color
  near the left and right edges. The waveform uses the lighter accent in
  dark appearance. The Mono appearance uses Icon Composer's System Light
  fill for the waveform so it remains legible in Clear and Tinted. Xcode
  also emits an ICNS for older macOS versions.
- **Accent colour.** `AccentColor.colorset`, written from the same values as
  `Palette.accent`; `DesignTokensTests` fails if the two differ.
- **Menu bar glyphs.** Template PDFs, tinted by the system: `MenuIdle` (five
  bars), `MenuRecording` (the bars cut out of a filled lozenge, so the item
  lights up), `MenuProcessing` (the bars at rest, as dots), `MenuAttention`
  (the centre bar becomes an exclamation mark) and `MenuLocked` (the
  recording lozenge with a padlock in place of the centre bars, for a
  recording locked by a double press). `MenuStatus.glyph` picks one.

## Surfaces

- **Main window.** The sidebar groups Studio, History and Dictionary under Library, preferences under Settings, and Quick Guide and About under Help. The window keeps a shared toolbar while pages supply their own actions. Opening it puts Reecho in the
  Dock and the app switcher; closing it takes it out again, so day to day Reecho
  is a menu bar app (`DockPresence`). In Keys, click a shortcut to record a
  new one in a sheet. Save applies it immediately, and a conflict is shown
  next to the candidate. Restore Defaults resets both shortcuts. The Dictionary page is
  `Dictionary/DictionaryView.swift`.
- **Menu.** A native menu leads with current activity or the most important
  blocker; show that issue once and keep its recovery action with it. Start
  Memo records using the Studio preference. Start Meeting opens the same
  setup as Studio so people can choose audio sources and see the recording
  notice. While recording, the two starts give way to Stop and Save. Recent
  Dictation shows a short, one-line excerpt next to Copy and Paste. The
  excerpt opens History only if its entry is still listed there; otherwise
  it is plain text. Copy and Paste use the full transcript. Open Reecho,
  Settings, and Quit complete the menu; History, Quick Guide and Software
  Updates remain in the app.
- **Settings.** General groups startup, dictation and microphone controls.
  Choose Find a Setting (Command-F in General) to search names and common
  terms such as “hotkey” or “pill”. When no setting matches every word,
  show the closest matches instead. Each result shows its destination pane.
  Return opens the first match, expanding any containing disclosure before
  scrolling to its setting. Escape closes search without changing a setting.
  Keys groups dictation and other shortcuts; Sounds & Feedback
  separates sound and trackpad previews.
- **Pill.** See [`pill-motion-sound.md`](pill-motion-sound.md). A locked
  recording shows a padlock between Cancel and Stop.
- **Setup.** Five steps, one default button per step. The Accessibility step offers the
  system prompt and a direct link to Settings. If access is revoked after setup, opening
  Settings becomes the primary action. Open Reecho and Skip Practice both bring
  the main window forward and open a three-step Quick Guide tour: dictation,
  History, and Studio. Skip Tour (or Escape) leaves the guide open, with the
  configured shortcut and a sample sentence in a working field.
  Dictionary and History empty states offer a next action.

Studio pairs each recording with its selectable transcript. A single prominent
button starts recording and changes to Stop & Save. A menu-bar recording
indicator and stop action remain available away from the Studio window.
Storage shows the active library location. Models distinguishes the active profile from the one being inspected and shows the download size before the user applies it.

## Website

The hero shows 360 pairs of positive and negative peaks from a locally
synthesized reading of “Can we move tomorrow’s call to ten?”
One canvas carries the phrase behind the hero, shortcut demo and app windows.
Each peak keeps its horizontal position. As the reader scrolls, the wave
moves lower by up to an eighth of the viewport height, with a slight
rise and fall between examples. Scrolling out of the hero sends a crest
through the signal. Hover sends a short crest in both directions from the pointer.
The neighboring bars lift and fall in place, then settle even if the pointer
holds still. Moving to another cluster starts a fresh ripple. In the demos, the
exposed peaks nearest the pictured pill trace that example’s spoken phrase.
They start with the listening state, release during processing and reach
rest as the text appears. Replay starts the phrase clock again.
Reduce Motion uses a still print and immediately shows the completed examples.

The interactive sample presses the shortcut once its controls are in view and
inserts the demo sentence on release. Visitors can take over or replay it.
Reduce Motion keeps this sample manual. It requests no microphone access. Further down, the VS Code comment introduces the shortcut, the GitHub
review shows how to reuse the last transcript, the AI prompt demonstrates the
hands-free lock, and the TextEdit note explains offline transcription and History.

Studio follows the shortcut demo with a full-size link to a capture of a saved memo.
The audio player and transcript appear together, with storage choices and speech
profiles underneath. The screenshot shows the saved memo at rest.

Each staged desktop has the native Reecho menu glyph and a pill captured from
the Mac app. Playback starts when the pill itself is visible. The menu glyph, pill and
text move through recording, processing and insertion together. Each example
can be replayed. Visitors using Reduce Motion can step through it by hand. The editor and document are original app
screenshots. GitHub and the AI composer are labeled mockups. The screenshots
open at full size. The GitHub links open the Reecho source repository.

Shared website links use the editorial headline, Reecho icon and the same
printed waveform as the homepage. The 1200 × 630 card works at Messages
thumbnail size. Each page supplies its own description and canonical URL.

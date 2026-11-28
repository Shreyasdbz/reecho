# Design system

How Reecho looks, moves, sounds and feels. The values live in code, in
`packages/ReechoCore/Sources/ReechoCore/Design/DesignTokens.swift` (colour,
type, spacing, radii, elevation, motion), `Interface/Sounds.swift` (sound) and
`Interface/Haptics.swift` (haptics), and are unit-tested there
(`DesignTokensTests`, `SoundsTests`, `SettingsTests`). The app target turns
them into SwiftUI and AppKit values in `apps/mac/Reecho/Design/Theme.swift` and
builds every surface from the components in `Design/Components.swift`. This
page describes the same values; when they change in code, change them here.

Rule for views: no literal colour, font size, padding, radius, shadow or
animation duration. Use a token. A size that belongs to one drawing only (the
width of a waveform bar) is a named constant next to that drawing.

## Principles

- **Neutral first.** Windows, cards, text and controls are warm-neutral greys.
  The accent appears on the one thing on a surface that is selected, primary or
  live, and nowhere else.
- **Native.** SF type, SF Symbols, standard controls and standard window
  behaviour. Nothing should feel ported.
- **Quiet.** Small type, thin separators, soft shadows, short motion, low
  sounds. A dictation tool is used hundreds of times a day.
- **Original.** Layout and interaction follow the conventions of Wispr Flow and
  other Mac utilities (a floating pill, a sidebar window; see
  [`pill-motion-sound.md`](pill-motion-sound.md) for sources). The icon, the
  glyphs, the sounds and the wording are Reecho's own.

## Colour

Each token has a light and a dark value, and where it matters a value for
Increase Contrast. `ColorToken.resolved(_:)` picks one.

| Token | Light | Dark | Use |
| --- | --- | --- | --- |
| `window` | `#FAF9FA` | `#151416` | Window background |
| `sidebar` | `#F2F1F2` | `#1B1A1D` | Sidebar background |
| `surface` | `#FFFFFF` | `#212023` | Cards and grouped rows |
| `surfaceSunken` | `#F1F0F1` | `#2A292D` | Hovered rows, key caps, wells |
| `separator` | `#1A191B` 9% | `#F3F2F4` 10% | Hairlines and card borders (42% / 48% with Increase Contrast) |
| `textPrimary` | `#1A191B` | `#F3F2F4` | Titles and labels |
| `textSecondary` | `#5E5C61` | `#ABA8AF` | Explanations |
| `textTertiary` | `#76737A` | `#8B8890` | Placeholders, footnotes |
| `accent` | `#6B1D4F` | `#D993BF` | Accent text, glyphs, selection marks |
| `accentFill` | `#6B1D4F` | `#8A2C67` | Filled primary button, switch, slider; content is `onAccent` (white) |
| `accentSoft` | accent 9% | accent 16% | Selected sidebar row, accent badge |
| `success` | `#23704A` | `#74CC9C` | Granted, ready |
| `warning` | `#8A5300` | `#EDB14A` | Needs attention |
| `danger` | `#A6261F` | `#FF8A7F` | Failed, destructive |

The accent is a deep violet-maroon. In dark mode the text form is lifted to a
lighter tint so it stays readable, and the fill stays deep.

The pill floats over other apps, so it is the same dark capsule in both
appearances: `pillBackground` `#121113` at 90% (56% at rest), a white stroke at
16% (28% at rest), white content, `pillLive` `#C2468F` for the stop button,
`pillError` `#FF8A7F`, `pillWarning` `#EDB14A`.

Contrast is tested, not assumed: primary and secondary text meet WCAG AA
(4.5:1) on window, sidebar and surface in both appearances, `onAccent` on
`accentFill` meets AA, and the Increase Contrast values are never lower in
contrast than the standard ones.

## Type

San Francisco throughout (the system font), sizes in points.

| Style | Size | Weight | Use |
| --- | --- | --- | --- |
| `display` | 26 | light | Setup titles, the app name |
| `title` | 20 | regular | Page titles |
| `heading` | 13 | semibold | Row titles, empty-state titles |
| `body` | 13 | regular | Text |
| `bodyEmphasis` | 13 | medium | Sidebar rows, buttons |
| `callout` | 12 | regular | Row explanations |
| `caption` | 11 | regular | Section labels (uppercase), badges, footnotes |
| `pill` | 12 | medium | Text in the pill |
| `mono` | 12 | regular, monospaced | Versions, revisions, key caps |

## Spacing, radii, elevation

Spacing is a 4-point grid: `xxs` 2, `xs` 4, `sm` 8, `md` 12, `lg` 16, `xl` 24,
`xxl` 32, `xxxl` 48.

Radii: `xs` 4 (key caps), `sm` 6 (buttons, sidebar rows, fields), `md` 10
(cards), `lg` 14 (panels). Corners are continuous. The pill, badges and
switches are capsules.

| Elevation | Shadow (light / dark opacity, blur, y) | Use |
| --- | --- | --- |
| `flat` | none | Resting pill, rows |
| `card` | 5% / 24%, 2, 1 | Cards, secondary buttons |
| `raised` | 10% / 36%, 10, 4 | Popovers |
| `floating` | 26% / 44%, 14, 5 | The active pill |

Cards separate from the window mostly by their fill and a hairline; the shadow
is a hint, not the edge.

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

`apps/mac/scripts/make-icon.swift` draws the app icon and the menu bar glyphs
and writes them into `Reecho/Assets.xcassets`. Run it again after changing it:

```sh
cd apps/mac && swift scripts/make-icon.swift
```

- **App icon.** A rounded square in the accent, lit from the top, with seven
  white bars: a voice and its fading echo on either side. All ten macOS sizes
  (16 to 512 points at 1x and 2x) are drawn from the same vector code; at 32
  pixels and below there are five bars, drawn stronger, so they stay distinct.
- **Menu bar glyphs.** Template PDFs, tinted by the system: `MenuIdle` (five
  bars), `MenuRecording` (the bars cut out of a filled lozenge, so the item
  lights up), `MenuProcessing` (the bars at rest, as dots) and `MenuAttention`
  (the centre bar becomes an exclamation mark). `MenuStatus.glyph` picks
  one.

## Components

`Design/Components.swift`: `Card` (grouped rows on `surface`), `SettingRow`
(title, explanation, control), `RowDivider`, `ReechoButtonStyle` (primary,
secondary, quiet, destructive), `KeyCaps`, `Badge`, `StatusMark`, `EmptyState`,
`TextLink`. Pages are a `PageScaffold` (title, subtitle, scrolling content at a
fixed maximum width) inside `MainWindowView`.

## Surfaces

- **Main window.** Sidebar (General, Keys, Dictionary, History / Sounds &
  Feedback, Models / Privacy, About) and a page. Opening it puts Reecho in the
  Dock and the app switcher; closing it takes it out again, so day to day Reecho
  is a menu bar app (`DockPresence`).
- **Menu bar panel.** Status, anything that needs attention, the last
  transcript, and rows that open the window.
- **Pill.** See [`pill-motion-sound.md`](pill-motion-sound.md).
- **Setup.** Five steps, one decision each, a progress mark at the top and one
  primary button.

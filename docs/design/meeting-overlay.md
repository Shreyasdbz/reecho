# Meeting overlay: research and interaction spec

Status: 2026-11-29. Extends the existing dictation pill
([`pill-motion-sound.md`](pill-motion-sound.md)) into a unified, movable
floating overlay for both dictation and Studio meetings. Shipped behind a
Settings toggle (**Meeting overlay**, off by default) while the interaction is
validated.

## Reference research

Two desktop products set the bar for unobtrusive macOS voice overlays: Granola
for meeting notes and Wispr Flow for floating dictation and Notetaker
persistence. All claims below come from their public documentation read on
2026-11-29.

### Granola

Sources:
- [How transcription works](https://docs.granola.ai/help-center/taking-notes/transcription)
- [Take snapshots of shared screens](https://docs.granola.ai/help-center/taking-notes/capture-shared-screens)
- [Granola + Google Meet integration](https://www.granola.ai/blog/granola-google-meet-integration-recording-transcription)

What Granola does well:
- **Explicit recording only, never stealth.** Transcription starts only when
  the user opens a note or clicks a notification; live animated green bars
  confirm capture at a glance.
- **Unobtrusive persistent presence when another app is in front.** As soon as
  the user switches to Zoom, Meet, slides, or a browser, a compact floating
  *live meeting indicator* stays visible on screen. Clicking it jumps directly
  back to the note; dragging its handle moves it out of the way.
- **Opt-out toggle in General settings.** Users can turn off *Live meeting
  indicator* in Settings > General when they do not want floating chrome.
- **Glanceable live transcript and pause.** Users can inspect incoming words
  and pause capture without ending the meeting or losing the note.

What we leave behind:
- Granola sends audio to cloud transcription and generates AI summaries remotely.
  Reecho stays 100% local and never adds a network call.
- Granola's shared-screen snapshot capture requires Screen Recording permission
  and captures screen frames. Reecho never requests screen frames.

### Wispr Flow

Sources:
- [Move and Dock the Flow Bar on Desktop](https://docs.wisprflow.ai/articles/1790396454-move-and-dock-the-flow-bar-on-desktop)
- [Troubleshooting the Flow Bar](https://docs.wisprflow.ai/articles/5002934560-why-is-the-wispr-bar-is-not-appearing-or-disappearing)
- [Recording a meeting with Notetaker](https://docs.wisprflow.ai/articles/9238501024-recording-a-meeting-with-notetaker-beta)
- [Getting started with Notetaker](https://docs.wisprflow.ai/articles/3665250541-getting-started-with-notetaker-beta)

What Wispr Flow does well:
- **Single unified floating surface.** Dictation and Notetaker share one dark
  floating bar rather than spawning competing panels.
- **Active meeting overrides resting hide.** Even when the bar is hidden at rest
  or snoozed, an active meeting keeps the recording pill visible so the user
  always knows audio is live and can return to the note with one click.
- **Window lifecycle separation.** Closing the meeting notepad does not stop
  recording; the floating pill remains the live anchor back to the session.
- **Respects macOS geometry and Spaces.** The panel stays clear of the menu bar
  and Dock (`visibleFrame`), survives Space switches and `Cmd+Tab`, floats over
  full-screen Spaces, and cancels an in-progress drag on `Esc`.
- **Remembers position across launches.** Moving the bar off the default bottom
  centre prevents it from covering bottom-centre controls like Gmail's Send
  button or call toolbars.

What we improve on:
- Wispr Flow restricts positioning to three edge drop zones (bottom, left,
  right). Reecho allows **free dragging anywhere** within a display's usable
  frame, remembered **per display**, with **shake-to-reset** (rapid direction
  reversals during a drag) to snap cleanly back to default bottom-centre with a
  spring.

## Design principles

1. **One overlay, not two.** Extend `PillPresenter`, `PillPanel`, and `PillView`
   so dictation and meeting capture share one non-activating panel, one visual
   language (dark translucent capsule, white content, lifted violet-maroon live
   accent `#C2468F`), and one position memory.
2. **Toggleable rollout.** **Meeting overlay** in General settings defaults to
   `false`. When off, Studio recordings hide the dictation pill as before. When
   on, Studio recordings and meetings transition the pill into the persistent
   meeting overlay.
3. **Zero network calls, lightweight.** All state, placement, shake detection,
   level metering, and live preview text come from existing local Studio state
   in `ReechoCore` and `StudioModel`. No polling loops beyond the existing
   2-second health tick; no timer runs while idle.
4. **Apple-native restraint.** No neon borders, no marketing copy, no stacked
   toolbars. SF Symbols, system text styles with monospaced digits for elapsed
   time, and Reecho's existing `Palette`, `Spacing`, `Elevation`, and `Motion`
   tokens.

## States

`PillPhase` grows three meeting phases alongside the existing dictation phases.
One phase is active at a time.

| Phase | When | Shows | Size (pt) |
| --- | --- | --- | --- |
| `resting` | Idle, no meeting, no blocking health issue | Short dark capsule; expands slightly on hover | 38 × 8 (56 × 18 hovered) |
| `recording(handsFree: false)` | Dictation key held | 9-bar live waveform with violet-maroon centre | 70 × 24 |
| `recording(handsFree: true)` | Locked dictation | Cancel, lock, 9-bar waveform, Stop | 124 × 24 |
| `processing` | Dictation transcribing / inserting | Three travelling segments in a track | 70 × 24 |
| `meetingRecording` | Studio recording active and Meeting overlay enabled | Live recording dot, compact 7-bar meter, monospaced elapsed time (`MM:SS` / `H:MM:SS`), optional single-line live preview excerpt, Pause, Stop, Open Note, Pin/Minimize (collapses to 56 × 18 pill when unpinned, expands on hover) | 224 × 28 (316 × 44 with live preview; 56 × 18 minimized) |
| `meetingPaused` | Studio recording paused and Meeting overlay enabled | Muted amber pause indicator, "Paused" + frozen elapsed time, Resume, Stop, Open Note, Pin/Minimize | 224 × 28 (56 × 18 minimized) |
| `meetingSaving` | Studio saving, transcribing, or detecting speakers | Processing pulse + status label ("Saving…", "Transcribing…", "Finding speakers…") + Open Note, Pin/Minimize | 200 × 28 (56 × 18 minimized) |
| `inserted`, `cancelled`, `nothingHeard`, `error`, `attention` | Existing dictation outcomes and health alerts | Unchanged from [`pill-motion-sound.md`](pill-motion-sound.md) | Unchanged |

### Precedence and visibility

- While a Studio meeting/memo is active (`recording`, `paused`, `saving`,
  `transcribing`, `detecting`) and **Meeting overlay** is enabled:
  - The overlay always stays visible regardless of `PillVisibility`
    (`always` or `whileDictating`), mirroring Wispr Flow Notetaker so an active
    recording is never invisible.
  - Dictation hotkeys already yield while Studio is busy
    (`hasSeparateAudioSession`), so dictation and meeting phases never collide.
  - Clicking the pill body or the Open Note button brings the main window to
    Studio and focuses the active recording.
  - Closing the Studio window does not stop capture; the overlay stays live
    until the user stops or saves.
- When **Meeting overlay** is disabled (default):
  - Studio recordings hide the pill (`isPillVisible == false`), preserving prior
    behavior.
  - Free drag-anywhere, per-display remembered position, and shake-to-reset
    still work on the dictation pill itself, with a 6 pt drag threshold so
    clicks on the resting pill still start hands-free dictation.

### Meeting overlay anatomy

Compact mode (before the first live preview phrase arrives, or when live preview
is unavailable):

```
┌───────────────────────────────────────────────────────────┐
│  ●  ▮▮▮▮▮  04:18    [ ❚❚ ]  [ ■ ]  [ ↗ ]                 │
└───────────────────────────────────────────────────────────┘
```

With glanceable live transcript line (when `livePassages` has text):

```
┌───────────────────────────────────────────────────────────┐
│  ●  ▮▮▮▮▮  04:18    [ ❚❚ ]  [ ■ ]  [ ↗ ]                 │
│  "…we should ship the overlay behind a toggle first."     │
└───────────────────────────────────────────────────────────┘
```

- **Live indicator (`●`):** Filled `Palette.pillLive` circle (`#C2468F`). Gently
  pulses opacity (`0.55…1.0` over 1.6 s) while recording; holds solid under
  Reduce Motion. Switches to a solid `Palette.pillWarning` (`#EDB14A`) pause
  glyph when paused so recording vs paused is unmistakable without reading text.
- **Live level:** 7-bar compact `Waveform` fed from `StudioInputMeter`. Collapses
  to a flat muted dot row when silent; holds a static arch under Reduce Motion.
- **Elapsed time:** Monospaced digits (`.monospacedDigit()`), formatted `MM:SS`
  under one hour and `H:MM:SS` at or above one hour. Paused intervals do not
  advance the clock.
- **Glanceable last transcript line:** Displays the trimmed tail of the latest
  non-empty `livePassages` entry, single line with head/tail truncation so the
  most recent words remain readable. Never persists to disk; disappears when
  paused or saving.
- **Quick actions:**
  - **Pause / Resume** (`pause.fill` / `play.fill`): Pauses or resumes audio
    capture without ending the draft. While paused, no microphone or call audio
    samples are written to disk or sent to live preview, and the input meter
    drops to zero.
  - **Stop** (`stop.fill`, tinted `Palette.pillLive`): Stops capture and starts
    saving and transcription (`meetingSaving`).
  - **Open Note** (`arrow.up.forward.app` or clicking the pill body): Activates
    the app and opens the main window to Studio.

## Persistence across Spaces and full-screen apps

`PillPanel` remains a borderless, non-activating `NonKeyPanel` (`canBecomeKey =
false`, `canBecomeMain = false`):

- `level = .statusBar`
- `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]`
- `hidesOnDeactivate = false`, `isFloatingPanel = true`

Clicking Pause, Resume, or Stop never steals keyboard focus from the user's call
app or editor. Only Open Note explicitly brings Reecho's main window forward.

## Drag anywhere and per-display position memory

### Interaction

- **Drag threshold:** Pointer movement of at least `6 pt` after mouse-down begins
  a drag. Movements under `6 pt` remain a normal click.
- **Free placement:** Dragging moves the panel smoothly anywhere within the
  current display's usable `visibleFrame` (respecting the menu bar and Dock)
  with a `6 pt` edge inset.
- **Cross-display drag:** Dragging onto another display moves the panel onto
  that display and saves the position under the destination display's key on
  release.
- **Cancel drag:** Pressing `Escape` while dragging cancels the drag and returns
  the panel to its pre-drag position without changing saved coordinates.
- **No timer fighting:** While a drag is active, the periodic 2-second
  reposition timer is suspended so the panel never snaps away from the pointer.

### Per-display storage (`OverlayPlacement` in `ReechoCore`)

- Each display is identified by a stable key (e.g. display UUID string from
  `CGDisplayCreateUUIDFromDisplayID`, falling back to display ID).
- Position is stored as **normalized coordinates** `(x: Double, y: Double)` in
  `0...1` representing the pill's horizontal and vertical progress across the
  display's clamped usable range:
  - `x = 0.5, y = 0.0` is the default bottom-centre position.
  - Storing normalized fractions ensures the overlay stays inside the visible
    frame when the Dock changes sides, hides in full screen, or display
    resolution changes.
- Multi-display behavior:
  - When a display has a saved custom position, the overlay opens and anchors
    there on that display.
  - When moving to a display with no saved position, the overlay uses bottom
    centre (`x = 0.5, y = 0.0`).
  - On `NSApplication.didChangeScreenParametersNotification`, the panel
    re-clamps to the active display's `visibleFrame`.

## Shake-to-reset gesture (`DragShakeDetector` in `ReechoCore`)

Modelled after macOS's familiar "shake mouse pointer to locate" muscle memory,
but scoped strictly to an active overlay drag:

- **Algorithm:** As pointer coordinates `(x, y, timestamp)` arrive during a drag:
  1. Maintain a rolling window of `0.55 s`.
  2. Track directional segments along the horizontal axis (or whichever axis has
     greater displacement on each reversal, supporting both horizontal and
     diagonal shakes).
  3. A **direction reversal** is recorded whenever displacement reverses sign
     after travelling at least `18 pt` in the previous direction.
  4. When **3 reversals** (4 consecutive half-swings) occur within `0.55 s`, the
     detector fires `reset`.
- **False-positive resistance:** Slow positioning, single corrections, or tiny
  trackpad jitter (< 18 pt) never trigger a reset.
- **Feedback on reset:**
  - Clears the saved custom position for the current display.
  - Ends the drag and animates the panel back to default bottom-centre with a
    spring (`Motion.expressive`: response `0.34 s`, damping `0.78`), or an
    immediate snap under Reduce Motion.
  - Plays a subtle `HapticPattern.alignment` tap when haptics are enabled.
- **Non-gesture alternative:** General settings includes a **Reset Overlay
  Position** button (enabled whenever any display has a custom position) and
  the pill context menu offers **Reset Position**, so keyboard and assistive
  technology users never rely on a shake gesture.

## Reduce Motion, Accessibility, and Privacy

- **Reduce Motion:**
  - Phase size changes snap immediately with a `0.2 s` cross-fade.
  - Shake-to-reset snaps immediately to default bottom-centre without spring
    overshoot.
  - Recording dot stays solid (no opacity pulse); waveform holds a steady arch;
    processing segments hold solid.
- **Accessibility:**
  - The overlay exposes a combined status label (e.g. `"Reecho meeting:
    recording, 4 minutes 18 seconds"`) and individual VoiceOver buttons for
    **Pause**, **Resume**, **Stop and Save**, and **Open Note**.
  - High-contrast tokens (`Palette.pillBackground`, `Palette.pillStroke`,
    `Palette.pillContentMuted`) automatically apply under Increase Contrast.
  - **Reset Overlay Position** in Settings and right-click menu provides a
    motor-accessible alternative to shake-to-reset.
- **Privacy:**
  - Recording vs Paused is visually distinct (violet-maroon live dot + active
    bars vs amber pause glyph + frozen clock + flat meter).
  - Pausing stops writing samples to the draft file and stops feeding live
    transcription immediately — no hidden capture while paused.
  - All audio, live preview text, and position preferences stay strictly on the
    device. Zero network calls.
  - **Screen capture exclusion:** the right-edge live recording indicator sets
    `NSWindow.sharingType = .none` so macOS excludes it from standard
    screenshots and window shares wherever supported, and hides itself the
    instant recording stops (`.saving` or `.inactive`). Note: on modern macOS,
    ScreenCaptureKit full-display shares intentionally ignore `sharingType`;
    users sharing an entire display who want no on-screen badge can turn off
    **Show Studio recording indicator** in **Settings › General › Studio**.

## Right-edge live recording indicator (default on)

Because **Meeting overlay** is opt-in and off by default, Studio recordings
(meetings and voice memos) show a minimal, Granola-inspired **right-edge live
recording indicator** by default (`Show Studio recording indicator` in **Settings ›
General › Studio**, default `true`):

- **Form:** a small vertical dark capsule (`34 × 58` pt) docked to the right
  edge of the display's `visibleFrame` (`10` pt inset), showing the Reecho
  glyph above three live-level dots in `Palette.pillLive` (dimmed
  `Palette.pillWarning` when paused; static under Reduce Motion).
- **Presence & privacy:** joins all Spaces and floats over full-screen apps
  (`canJoinAllSpaces`, `fullScreenAuxiliary`, `level = .statusBar`), sets
  `sharingType = .none` so it stays out of screenshots and shared screens, and
  disappears the instant recording stops.
- **Interaction (first-click without focus):** hosted in `FirstMouseHostingView`
  (`acceptsFirstMouse(for:) -> true`), so both the indicator and every button on
  the expanded Meeting overlay fire on the first click without stealing focus.
  - **Click:** opens the active note in Studio — or, if the user minimized the
    expanded Meeting overlay (`–`), restores the expanded Meeting overlay.
  - **Hover:** reveals quick **Pause/Resume** and **Stop and Save** buttons to
    the left of the docked capsule.
  - **Vertical drag:** slides vertically along the right edge within
    `visibleFrame`, remembering the normalized vertical position per display.
- **Relationship to Meeting overlay:** when **Meeting overlay** is enabled in
  General Settings, the richer movable bar replaces the right-edge indicator.
  Clicking `–` on the Meeting overlay collapses it immediately to the
  right-edge indicator, and clicking the indicator restores it.

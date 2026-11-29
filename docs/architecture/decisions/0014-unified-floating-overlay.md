# ADR 0014. Unified movable floating overlay for dictation and meetings

Accepted, November 29, 2026.

## Context

Reecho already has a borderless, non-activating floating pill (`PillPanel` /
`PillView` / `PillPresenter`) for dictation, fixed at bottom centre of the
screen under the pointer, and hidden whenever Studio is recording. For meetings
and voice memos in Studio, users switch to their call app, browser, or slides
and lose sight of whether Reecho is recording, how long it has been running,
what it is hearing, or how to pause or stop without hunting for the Studio
window. Meanwhile, a fixed bottom-centre pill can overlap call toolbars or
composer send buttons.

## Decision

1. **Extend the existing pill rather than adding a second floating window.**
   `PillPhase` adds `.meetingRecording`, `.meetingPaused`, and `.meetingSaving`
   alongside dictation phases. One `NonKeyPanel` carries both workflows so the
   desktop never has two competing overlays, and visual tokens (`Palette.pill*`,
   `Motion`, `Elevation.floating`) stay consistent.
2. **Ship meeting overlay behind a Settings toggle, off by default.**
   `ReechoSettings.meetingOverlayEnabled` defaults to `false`. When off, Studio
   capture hides the pill as before. When on, an active Studio recording or
   meeting keeps the overlay visible across Spaces and full-screen apps even if
   `PillVisibility` is `whileDictating`.
3. **Keep placement and shake-to-reset pure in `ReechoCore`.**
   `OverlayPlacement`, `OverlayPositionStore` (normalized `0...1` coordinates
   per display key, clamped to `visibleFrame`), and `DragShakeDetector` (rapid
   direction reversals during drag) live in `ReechoCore/Interface` so they are
   unit-tested without AppKit. The Mac target only forwards pointer events,
   applies panel frames, and animates spring snap-back.
4. **Pause/resume happens at the Studio capture layer.**
   `MemoCapture` and `CallAudioCapture` support pausing and resuming without
   closing the draft file. While paused, incoming microphone and call samples
   are discarded before disk write and live preview, and the elapsed timer
   excludes paused intervals so privacy and timing stay truthful.

## Consequences

- Zero network calls are added; all state and preferences remain local.
- The pill panel hosts a slightly larger maximum size (`420 × 52 pt`) to fit
  the meeting controls and optional single-line live preview excerpt, while
  dictation phases keep their existing compact sizes.
- Per-display positions are persisted in `UserDefaults` under
  `ReechoSettings.Key.overlayPositions` and can be cleared via shake-to-reset
  or Settings > General > Reset Overlay Position.

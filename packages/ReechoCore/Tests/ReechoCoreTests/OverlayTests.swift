// OverlayTests.swift
// Covers meeting overlay phases, elapsed time and preview formatting,
// per-display normalized placement, position persistence, and shake-to-reset
// detection in ReechoCore.

import Testing

@testable import ReechoCore

@Suite struct OverlayTests {
    @Test func formatsElapsedSeconds() {
        #expect(MeetingOverlayState.formatElapsed(-5) == "00:00")
        #expect(MeetingOverlayState.formatElapsed(0) == "00:00")
        #expect(MeetingOverlayState.formatElapsed(9) == "00:09")
        #expect(MeetingOverlayState.formatElapsed(258) == "04:18")
        #expect(MeetingOverlayState.formatElapsed(3600) == "1:00:00")
        #expect(MeetingOverlayState.formatElapsed(3725) == "1:02:05")
    }

    @Test func extractsGlanceablePreviewLine() {
        #expect(MeetingOverlayState.previewLine(from: []) == nil)
        #expect(MeetingOverlayState.previewLine(from: ["   ", "\n\t"]) == nil)
        #expect(MeetingOverlayState.previewLine(from: ["Hello"], limit: 1) == nil)
        #expect(MeetingOverlayState.previewLine(from: ["First line", "  Second\n  line  "]) == "Second line")

        let long = "We should ship the movable meeting overlay behind a toggle first so everyone can test it safely."
        let line = MeetingOverlayState.previewLine(from: [long], limit: 40)
        #expect(line != nil)
        #expect(line!.hasPrefix("…"))
        #expect(line!.count <= 40)
        #expect(line!.hasSuffix("test it safely."))
    }

    @Test func presenterSurfacesMeetingStatesOnlyWhenToggleIsEnabled() {
        let presenter = PillPresenter()
        let active = MeetingOverlayState.recording(elapsedSeconds: 42, livePreview: "Let's ship this")
        let paused = MeetingOverlayState.paused(elapsedSeconds: 42)
        let saving = MeetingOverlayState.saving(status: "Transcribing…")

        // Toggle off: behaves identically to before.
        #expect(
            presenter.phase(state: .idle, meeting: active, meetingOverlayEnabled: false, at: 0) == .resting)
        #expect(
            !presenter.isVisible(
                .whileDictating, state: .idle, meeting: active, meetingOverlayEnabled: false, at: 0))

        // Toggle on: surfaces meeting states and stays visible even under whileDictating.
        let recPhase = presenter.phase(state: .idle, meeting: active, meetingOverlayEnabled: true, at: 0)
        #expect(recPhase == .meetingRecording(elapsedSeconds: 42, livePreview: "Let's ship this"))
        #expect(recPhase.isMeeting && recPhase.name == "meetingRecording")
        #expect(
            presenter.isVisible(.whileDictating, state: .idle, meeting: active, meetingOverlayEnabled: true, at: 0))

        let pausePhase = presenter.phase(state: .idle, meeting: paused, meetingOverlayEnabled: true, at: 0)
        #expect(pausePhase == .meetingPaused(elapsedSeconds: 42))
        #expect(pausePhase.isMeeting && pausePhase.name == "meetingPaused")

        let savePhase = presenter.phase(state: .idle, meeting: saving, meetingOverlayEnabled: true, at: 0)
        #expect(savePhase == .meetingSaving(status: "Transcribing…"))
        #expect(savePhase.isMeeting && savePhase.name == "meetingSaving")

        // Inactive meeting falls back to resting.
        #expect(
            presenter.phase(state: .idle, meeting: .inactive, meetingOverlayEnabled: true, at: 0) == .resting)
        #expect(!PillPhase.resting.isMeeting)
    }

    @Test func meetingPhaseSizesFitWithinMaximum() {
        let phases: [PillPhase] = [
            .meetingRecording(elapsedSeconds: 10, livePreview: nil),
            .meetingRecording(elapsedSeconds: 10, livePreview: ""),
            .meetingRecording(elapsedSeconds: 10, livePreview: "Preview text"),
            .meetingPaused(elapsedSeconds: 10),
            .meetingSaving(status: "Saving…"),
        ]
        for phase in phases {
            let size = PillSize.size(for: phase)
            #expect(size.width > 0 && size.width <= PillSize.maximum.width)
            #expect(size.height > 0 && size.height <= PillSize.maximum.height)
        }
        let compact = PillSize.size(for: .meetingRecording(elapsedSeconds: 10, livePreview: nil))
        let expanded = PillSize.size(for: .meetingRecording(elapsedSeconds: 10, livePreview: "Words"))
        #expect(expanded.width > compact.width && expanded.height > compact.height)

        let minimized = PillSize.size(
            for: .meetingRecording(elapsedSeconds: 10, livePreview: "Words"),
            hovered: false, meetingExpanded: false)
        let hoverExpanded = PillSize.size(
            for: .meetingRecording(elapsedSeconds: 10, livePreview: "Words"),
            hovered: true, meetingExpanded: false)
        #expect(minimized.width < compact.width && minimized.height < compact.height)
        #expect(hoverExpanded == expanded)
    }

    @Test func placementMapsAndClampsWithinVisibleFrame() {
        let frame = OverlayRect(minX: 0, minY: 40, width: 1440, height: 860)
        let panel = PillSize(width: 438, height: 92)
        let margin = 19.0

        // Default bottom centre.
        let bottomCenter = OverlayPlacement.panelOrigin(for: nil, in: frame, panelSize: panel, margin: margin)
        #expect(bottomCenter.x == (frame.midX - panel.width / 2).rounded())
        #expect(bottomCenter.y == (frame.minY + OverlayPlacement.edgeInset - margin).rounded())

        // Round-trip top-right corner.
        let topRight = OverlayNormalizedPoint(x: 1, y: 1)
        let topRightOrigin = OverlayPlacement.panelOrigin(for: topRight, in: frame, panelSize: panel, margin: margin)
        let recovered = OverlayPlacement.normalized(from: topRightOrigin, in: frame, panelSize: panel, margin: margin)
        #expect(abs(recovered.x - 1) < 0.01 && abs(recovered.y - 1) < 0.01)

        // Clamping keeps dragged origins inside visibleFrame.
        let wayOutside = OverlayPoint(x: -500, y: 5000)
        let clamped = OverlayPlacement.clampedOrigin(wayOutside, in: frame, panelSize: panel, margin: margin)
        #expect(clamped.x == (frame.minX + OverlayPlacement.edgeInset - margin).rounded())
        #expect(clamped.y == (frame.maxY - OverlayPlacement.edgeInset + margin - panel.height).rounded())

        // Degenerate tiny screen does not crash or produce NaN.
        let tiny = OverlayRect(minX: 0, minY: 0, width: 100, height: 40)
        let tinyNorm = OverlayPlacement.normalized(
            from: OverlayPoint(x: 0, y: 0), in: tiny, panelSize: panel, margin: margin)
        #expect(tinyNorm == .defaultBottomCenter)
        #expect(OverlayNormalizedPoint(x: .nan, y: 2.5) == OverlayNormalizedPoint(x: 0, y: 1))
    }

    @Test func positionStorePersistsPerDisplayAndResets() {
        var store = OverlayPositionStore()
        #expect(!store.hasCustomPositions)
        #expect(store.storedValue == nil)

        store.setPosition(OverlayNormalizedPoint(x: 0.2, y: 0.8), for: "display-a")
        store.setPosition(OverlayNormalizedPoint(x: 0.9, y: 0.1), for: "display-b")
        store.setPosition(OverlayNormalizedPoint(x: 0.5, y: 0.5), for: "")
        #expect(store.hasCustomPositions)
        #expect(store.positions.count == 2)

        let roundTripped = OverlayPositionStore(storedValue: store.storedValue)
        #expect(roundTripped == store)
        #expect(roundTripped.position(for: "display-a") == OverlayNormalizedPoint(x: 0.2, y: 0.8))

        store.reset(displayID: "display-a")
        #expect(store.position(for: "display-a") == nil)
        #expect(store.position(for: "display-b") != nil)

        store.resetAll()
        #expect(!store.hasCustomPositions)
        #expect(OverlayPositionStore(storedValue: "not-json") == OverlayPositionStore())
    }

    @Test func shakeDetectorTriggersOnRapidReversalsAndIgnoresSlowOrTinyMoves() {
        var detector = DragShakeDetector()
        func feed(_ x: Double, _ y: Double, at time: Double) -> Bool {
            detector.record(point: OverlayPoint(x: x, y: y), at: time)
        }

        // Rapid horizontal shake: right -> left -> right -> left within 0.4s.
        #expect(!feed(100, 100, at: 1.00))
        #expect(!feed(140, 102, at: 1.08))
        #expect(!feed(105, 100, at: 1.16))  // reversal 1
        #expect(!feed(145, 101, at: 1.24))  // reversal 2
        #expect(feed(100, 99, at: 1.32))  // reversal 3 -> trigger

        // Vertical shake also works.
        #expect(!feed(100, 100, at: 2.00))
        #expect(!feed(100, 130, at: 2.08))
        #expect(!feed(100, 100, at: 2.16))
        #expect(!feed(100, 135, at: 2.24))
        #expect(feed(100, 100, at: 2.32))

        // Tiny trackpad jitter (< 18 pt) never triggers.
        detector.reset()
        for step in 0..<10 {
            let x = step.isMultiple(of: 2) ? 100.0 : 112.0
            #expect(!feed(x, 100, at: 3.0 + Double(step) * 0.04))
        }

        // Slow deliberate repositioning (> window between swings) never triggers.
        detector.reset()
        #expect(!feed(100, 100, at: 10.0))
        #expect(!feed(200, 100, at: 10.5))
        #expect(!feed(100, 100, at: 11.2))
        #expect(!feed(200, 100, at: 11.9))
        // Horizontal repositioning followed by a vertical shake in one continuous drag still resets.
        detector.reset()
        #expect(!feed(100, 100, at: 20.00))
        #expect(!feed(220, 100, at: 20.08))
        #expect(!feed(220, 130, at: 20.16))
        #expect(!feed(220, 100, at: 20.24))
        #expect(!feed(220, 135, at: 20.32))
        #expect(feed(220, 100, at: 20.40))
    }

    @Test func liveIndicatorResolvesDefaultOnReplacementAndImmediateStop() {
        let recording = MeetingOverlayState.recording(elapsedSeconds: 42, livePreview: "Hello")
        let paused = MeetingOverlayState.paused(elapsedSeconds: 42)
        let saving = MeetingOverlayState.saving(status: "Saving…")

        // Default: indicator on, meeting overlay off -> shows during recording and paused.
        #expect(
            StudioRecordingIndicatorState.resolve(
                meeting: recording, indicatorEnabled: true, meetingOverlayEnabled: false) == .recording)
        #expect(
            StudioRecordingIndicatorState.resolve(
                meeting: paused, indicatorEnabled: true, meetingOverlayEnabled: false) == .paused)

        // Privacy: disappears immediately when recording stops (saving or inactive).
        #expect(
            StudioRecordingIndicatorState.resolve(
                meeting: saving, indicatorEnabled: true, meetingOverlayEnabled: false) == .hidden)
        #expect(
            StudioRecordingIndicatorState.resolve(
                meeting: .inactive, indicatorEnabled: true, meetingOverlayEnabled: false) == .hidden)

        // Disabled in Settings -> hidden.
        #expect(
            StudioRecordingIndicatorState.resolve(
                meeting: recording, indicatorEnabled: false, meetingOverlayEnabled: false) == .hidden)

        // Richer Meeting overlay replaces the indicator while expanded.
        #expect(
            StudioRecordingIndicatorState.resolve(
                meeting: recording, indicatorEnabled: true, meetingOverlayEnabled: true,
                meetingOverlayMinimized: false) == .hidden)
    }

    @Test func minimizeCollapsesMeetingOverlayToEdgeIndicatorAndClickRestores() {
        let recording = MeetingOverlayState.recording(elapsedSeconds: 90, livePreview: "Action item")
        let presenter = PillPresenter()

        // Expanded meeting overlay: pill shows meeting, edge indicator hidden.
        #expect(
            presenter.phase(
                state: .idle, meeting: recording, meetingOverlayEnabled: true,
                meetingOverlayMinimized: false, at: 1)
                == .meetingRecording(elapsedSeconds: 90, livePreview: "Action item"))
        #expect(
            StudioRecordingIndicatorState.resolve(
                meeting: recording, indicatorEnabled: false, meetingOverlayEnabled: true,
                meetingOverlayMinimized: false) == .hidden)

        // Minimized meeting overlay: pill leaves meeting mode, edge indicator appears even if indicatorEnabled is false.
        #expect(
            presenter.phase(
                state: .idle, meeting: recording, meetingOverlayEnabled: true,
                meetingOverlayMinimized: true, at: 1) == .resting)
        #expect(
            !presenter.isVisible(
                .whileDictating, state: .idle, meeting: recording, meetingOverlayEnabled: true,
                meetingOverlayMinimized: true, at: 1))
        #expect(
            StudioRecordingIndicatorState.resolve(
                meeting: recording, indicatorEnabled: false, meetingOverlayEnabled: true,
                meetingOverlayMinimized: true) == .recording)
        #expect(
            StudioRecordingIndicatorState.clickAction(
                meetingOverlayEnabled: true, meetingOverlayMinimized: true) == .restoreMeetingOverlay)
        #expect(
            StudioRecordingIndicatorState.clickAction(
                meetingOverlayEnabled: false, meetingOverlayMinimized: false) == .openStudio)
    }

    @Test func liveIndicatorDotLevelsRespectReduceMotionAndPaused() {
        let reducedA = StudioRecordingIndicatorState.dotLevels(
            state: .recording, level: 0.8, tick: 1, reduceMotion: true)
        let reducedB = StudioRecordingIndicatorState.dotLevels(
            state: .recording, level: 0.2, tick: 12, reduceMotion: true)
        #expect(reducedA.count == 3)
        #expect(reducedA == reducedB)

        let paused = StudioRecordingIndicatorState.dotLevels(
            state: .paused, level: 0.9, tick: 4, reduceMotion: false)
        #expect(paused == [0.35, 0.35, 0.35])

        let lively = StudioRecordingIndicatorState.dotLevels(
            state: .recording, level: 0.7, tick: 3, reduceMotion: false)
        #expect(lively.count == 3)
        #expect(lively.allSatisfy { $0 >= 0 && $0 <= 1 })
    }

    @Test func edgeIndicatorPlacementLocksToRightEdgeAndPersistsVerticalPosition() {
        let frame = OverlayRect(minX: 0, minY: 40, width: 1440, height: 860)
        let panel = PillSize(width: 140, height: 90)
        let margin = 16.0

        let defaultOrigin = EdgeIndicatorPlacement.panelOrigin(
            for: nil, in: frame, panelSize: panel, margin: margin)
        let expectedX = (frame.maxX - EdgeIndicatorPlacement.rightEdgeInset + margin - panel.width).rounded()
        #expect(defaultOrigin.x == expectedX)

        // Dragging horizontally still locks X to right edge and clamps Y.
        let clampedTop = EdgeIndicatorPlacement.clampedOrigin(
            OverlayPoint(x: 200, y: 2000), in: frame, panelSize: panel, margin: margin)
        #expect(clampedTop.x == expectedX)
        #expect(clampedTop.y <= frame.maxY)

        let fraction = EdgeIndicatorPlacement.normalizedY(
            from: defaultOrigin, in: frame, panelSize: panel, margin: margin)
        #expect(abs(fraction - 0.5) < 0.01)

        var store = EdgeIndicatorPositionStore()
        #expect(!store.hasCustomPositions)
        store.setNormalizedY(0.72, for: "display-A")
        let restored = EdgeIndicatorPositionStore(storedValue: store.storedValue)
        #expect(restored.normalizedY(for: "display-A") == 0.72)
        store.resetAll()
        #expect(store.storedValue == nil)
    }

    @Test func studioRecordingIndicatorDefaultsOnAndPersists() {
        var storage = InMemorySettingsStorage()
        let defaults = ReechoSettings(storage: storage)
        #expect(defaults.studioRecordingIndicatorEnabled)
        #expect(!defaults.meetingOverlayEnabled)

        var custom = defaults
        custom.studioRecordingIndicatorEnabled = false
        custom.liveIndicatorPositions.setNormalizedY(0.25, for: "display-1")
        custom.write(to: &storage)

        let reloaded = ReechoSettings(storage: storage)
        #expect(!reloaded.studioRecordingIndicatorEnabled)
        #expect(reloaded.liveIndicatorPositions.normalizedY(for: "display-1") == 0.25)
    }
}

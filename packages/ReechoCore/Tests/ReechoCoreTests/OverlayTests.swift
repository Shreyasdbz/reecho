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
}

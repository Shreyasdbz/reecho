// PillModel.swift
// Feeds the pill view: holds ReechoCore's `PillPresenter`, the smoothed input
// level and the clock that ends the short-lived phases. The decisions are the
// presenter's; this file only gives it transitions, levels and time.

import Foundation
import Observation
import ReechoCore

@MainActor
@Observable
final class PillModel {
    /// The smoothed input level, 0...1.
    private(set) var level: Float = 0
    /// Advances with every level update; the waveform uses it to vary the bars.
    private(set) var tick = 0
    /// Counts errors, so the view can shake once for each.
    private(set) var errors = 0
    /// Whether the pointer is over the pill.
    var isHovered = false
    /// Whether the expanded meeting overlay was minimized to the right-edge live indicator.
    var isMeetingOverlayMinimized = false

    private var presenter = PillPresenter()
    private var time = ProcessInfo.processInfo.systemUptime
    @ObservationIgnored private var meter = LevelMeter()
    @ObservationIgnored private var expiry: Task<Void, Never>?

    #if DEBUG
        /// Set by the debug hook to show a phase without a dictation.
        var forcedPhase: PillPhase?
        var forcedReduceMotion: Bool?
        var forcedLiveIndicator: StudioRecordingIndicatorState?
        var forcedLiveIndicatorHover = false
    #endif

    func phase(
        state: DictationState, health: [HealthIssue], meeting: MeetingOverlayState = .inactive,
        meetingOverlayEnabled: Bool = false
    ) -> PillPhase {
        #if DEBUG
            if let forcedPhase { return forcedPhase }
        #endif
        return presenter.phase(
            state: state, health: health, meeting: meeting, meetingOverlayEnabled: meetingOverlayEnabled,
            meetingOverlayMinimized: isMeetingOverlayMinimized, at: time)
    }

    func apply(_ transition: DictationTransition, mode: HotkeyMode, capturesAudio: Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        presenter.apply(transition, mode: mode, capturesAudio: capturesAudio, at: now)
        if case .failed = transition.to { errors += 1 }
        if transition.to == .recording {
            meter.reset()
            level = 0
        }
        refresh(at: now)
    }

    func recordingStartedFromPill() {
        presenter.recordingStartedFromPill()
    }

    /// A double press locked the recording. A start that failed has nothing to lock.
    func lockRecording(state: DictationState) {
        if state == .recording { presenter.recordingLocked() }
    }

    func isVisible(
        _ visibility: PillVisibility, state: DictationState, health: [HealthIssue],
        meeting: MeetingOverlayState = .inactive, meetingOverlayEnabled: Bool = false
    ) -> Bool {
        #if DEBUG
            if forcedPhase != nil { return true }
        #endif
        return presenter.isVisible(
            visibility, state: state, health: health, meeting: meeting, meetingOverlayEnabled: meetingOverlayEnabled,
            meetingOverlayMinimized: isMeetingOverlayMinimized, at: time)
    }

    func dismiss() {
        presenter.dismiss()
        refresh(at: ProcessInfo.processInfo.systemUptime)
    }

    func show(_ blockLevel: AudioLevel) {
        level = meter.update(with: blockLevel)
        tick += 1
    }

    #if DEBUG
        func show(level: Float) {
            self.level = level
            tick += 1
        }
    #endif

    /// Moves the clock and comes back when a short-lived phase, or the linger after a dictation, ends.
    private func refresh(at now: Double) {
        time = now
        expiry?.cancel()
        guard let end = presenter.nextChange(after: now) else { return }
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(end - now))
            guard !Task.isCancelled else { return }
            self?.refresh(at: max(end, ProcessInfo.processInfo.systemUptime))
        }
    }
}

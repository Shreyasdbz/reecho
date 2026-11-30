// Pill.swift
// What the floating pill shows. `PillPresenter` turns session transitions,
// the health list and the clock into one `PillPhase`; the view draws that
// phase and decides nothing. Sizes, timings and motion parameters are here
// too, so the design is in one tested place (docs/design/pill-motion-sound.md).

import Foundation

/// A message in the pill with an optional fix.
public struct PillAlert: Sendable, Equatable {
    public let message: String
    public let fix: HealthFix?

    public init(message: String, fix: HealthFix? = nil) {
        self.message = message
        self.fix = fix
    }
}

/// Everything the pill can show.
public enum PillPhase: Sendable, Equatable {
    /// Nothing is happening: a small quiet capsule.
    case resting
    /// Recording. `handsFree` is a recording that runs with no key held: locked by a double press,
    /// started in toggle mode or started from the pill. The pill then shows a lock and carries
    /// cancel and stop buttons.
    case recording(handsFree: Bool)
    /// Transcribing or inserting.
    case processing
    /// The text was inserted. Shown briefly.
    case inserted
    /// The user cancelled. Shown briefly.
    case cancelled
    /// The recording held no speech. Shown briefly.
    case nothingHeard
    /// A dictation failed. Shown for a few seconds or until dismissed.
    case error(PillAlert)
    /// Dictation cannot work until something is fixed. Shown at rest for as long as it is true.
    case attention(PillAlert)
    /// Studio is actively recording a meeting or memo with the meeting overlay enabled.
    case meetingRecording(elapsedSeconds: Int, livePreview: String?)
    /// Studio capture is paused with the meeting overlay enabled.
    case meetingPaused(elapsedSeconds: Int)
    /// Studio is saving, transcribing, or detecting speakers with the meeting overlay enabled.
    case meetingSaving(status: String)

    /// Whether this phase represents an active Studio meeting or memo session.
    public var isMeeting: Bool {
        switch self {
        case .meetingRecording, .meetingPaused, .meetingSaving: true
        default: false
        }
    }

    /// Stable name, for logs, tests and the debug hook.
    public var name: String {
        switch self {
        case .resting: "resting"
        case .recording(let handsFree): handsFree ? "handsFree" : "recording"
        case .processing: "processing"
        case .inserted: "inserted"
        case .cancelled: "cancelled"
        case .nothingHeard: "nothingHeard"
        case .error: "error"
        case .attention: "attention"
        case .meetingRecording: "meetingRecording"
        case .meetingPaused: "meetingPaused"
        case .meetingSaving: "meetingSaving"
        }
    }
}

/// How long the short-lived phases stay, in seconds.
public struct PillTiming: Sendable, Equatable {
    public var inserted = 1.1
    public var cancelled = 0.7
    public var nothingHeard = 1.6
    public var error = 6.0
    /// How long the pill stays after a dictation ends when it is shown only while dictating.
    public var linger = 3.0

    public init() {}
}

/// Decides the pill's phase.
public struct PillPresenter: Sendable, Equatable {
    public var timing: PillTiming
    /// The short-lived phase left by the last transition and when it ends.
    private var transient: PillPhase?
    private var transientEnd = 0.0
    private var handsFree = false
    /// When the last dictation ended; the pill lingers from here when it is shown only while dictating.
    private var sessionEnd: Double?

    public init(timing: PillTiming = PillTiming()) {
        self.timing = timing
    }

    /// Records a session transition.
    /// - Parameters:
    ///   - mode: The hotkey mode in force; a recording started in toggle mode is hands-free.
    ///   - capturesAudio: `false` for paste-last and debug insertions, which have no recording.
    ///   - time: A monotonic timestamp in seconds.
    public mutating func apply(
        _ transition: DictationTransition, mode: HotkeyMode, capturesAudio: Bool = true, at time: Double
    ) {
        switch (transition.from, transition.to) {
        case (_, .recording):
            handsFree = mode == .toggle
            transient = nil
        case (.recording, .idle):
            show(.cancelled, for: timing.cancelled, at: time)
        case (.processing, .idle):
            show(.nothingHeard, for: timing.nothingHeard, at: time)
        case (.inserting, .idle):
            show(.inserted, for: timing.inserted, at: time)
        case (_, .failed(let reason)):
            show(.error(PillAlert(message: reason)), for: timing.error, at: time)
        case (.failed, .idle):
            transient = nil
        default:
            break
        }
        if transition.to.isResting, !transition.from.isResting { sessionEnd = time }
        // A session without a recording never showed the user a recording to cancel.
        if !capturesAudio, transient == .cancelled || transient == .nothingHeard { transient = nil }
    }

    /// Starts a hands-free recording from a click on the pill, whatever the hotkey mode is.
    public mutating func recordingStartedFromPill() {
        handsFree = true
    }

    /// A double press locked the recording under way: it is hands-free from here on.
    public mutating func recordingLocked() {
        handsFree = true
    }

    /// Ends a short-lived phase early (the user dismissed it).
    public mutating func dismiss() {
        transient = nil
    }

    /// The phase to show.
    /// - Parameters:
    ///   - state: Current dictation state.
    ///   - health: The current health issues; a failed dictation that one of them explains
    ///     offers that issue's fix, and a blocking issue is shown at rest.
    ///   - meeting: Active Studio meeting state, surfaced when `meetingOverlayEnabled` is `true`.
    ///   - meetingOverlayEnabled: Whether the user enabled the persistent meeting overlay.
    ///   - time: Monotonic timestamp in seconds.
    public func phase(
        state: DictationState, health: [HealthIssue] = [], meeting: MeetingOverlayState = .inactive,
        meetingOverlayEnabled: Bool = false, meetingOverlayMinimized: Bool = false, at time: Double
    ) -> PillPhase {
        if meetingOverlayEnabled {
            switch meeting {
            case .inactive: break
            case .recording(let elapsed, let preview):
                if !meetingOverlayMinimized {
                    return .meetingRecording(elapsedSeconds: elapsed, livePreview: preview)
                }
            case .paused(let elapsed):
                if !meetingOverlayMinimized {
                    return .meetingPaused(elapsedSeconds: elapsed)
                }
            case .saving(let status):
                return .meetingSaving(status: status)
            }
        }
        switch state {
        case .recording: return .recording(handsFree: handsFree)
        case .processing, .inserting: return .processing
        case .idle, .failed: break
        }
        if let transient, time < transientEnd {
            guard case .error(let alert) = transient else { return transient }
            let cause = HealthReport.issue(explaining: alert.message, in: health)
            return .error(
                PillAlert(message: cause.map(Self.alertMessage) ?? Self.short(alert.message), fix: cause?.fix))
        }
        if let issue = health.first(where: \.isBlocking) {
            return .attention(PillAlert(message: Self.alertMessage(issue), fix: issue.fix))
        }
        return .resting
    }

    /// Whether the pill is on screen under the visibility setting.
    ///
    /// Shown only while dictating, the pill is there during a session and for `timing.linger`
    /// after it ends, and whenever it has something to say: a failure until it times out, a
    /// blocking health issue for as long as it lasts, and an active Studio meeting when the
    /// meeting overlay is enabled and not minimized to the edge indicator.
    public func isVisible(
        _ visibility: PillVisibility, state: DictationState, health: [HealthIssue] = [],
        meeting: MeetingOverlayState = .inactive, meetingOverlayEnabled: Bool = false,
        meetingOverlayMinimized: Bool = false, at time: Double
    ) -> Bool {
        if meetingOverlayEnabled, meeting != .inactive {
            switch meeting {
            case .recording, .paused:
                if !meetingOverlayMinimized { return true }
            case .saving:
                return true
            case .inactive:
                break
            }
        }
        return switch visibility {
        case .always: true
        case .whileDictating:
            phase(state: state, health: health, at: time) != .resting || time < lingerEnd
        }
    }

    /// When the phase or the visibility next changes by itself, or `nil` when both stay until
    /// something happens.
    public func nextChange(after time: Double) -> Double? {
        let ends = [transient == nil ? nil : transientEnd, sessionEnd == nil ? nil : lingerEnd]
        return ends.compactMap { $0 }.filter { $0 > time }.min()
    }

    private var lingerEnd: Double {
        sessionEnd.map { $0 + timing.linger } ?? -.infinity
    }

    private mutating func show(_ phase: PillPhase, for duration: Double, at time: Double) {
        transient = phase
        transientEnd = time + duration
    }

    private static func alertMessage(_ issue: HealthIssue) -> String {
        issue.fix == .openAccessibilitySettings ? issue.detail : issue.title
    }

    /// The first sentence of a failure reason, cut to what fits in the pill.
    static func short(_ reason: String, limit: Int = 44) -> String {
        let first = reason.split(whereSeparator: { ".;:\n".contains($0) }).first.map(String.init) ?? reason
        let trimmed = first.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return "Dictation failed" }
        return trimmed.count <= limit ? trimmed : trimmed.prefix(limit - 1).trimmingCharacters(in: .whitespaces) + "…"
    }
}

/// When the pill is on screen: the user's setting.
public enum PillVisibility: Sendable, Equatable, CaseIterable {
    /// Always there once setup is done, as a small capsule at rest.
    case always
    /// Only during a dictation and for a few seconds after it; hidden at rest.
    case whileDictating

    /// Whether setup lets the pill show at all. The pill stays hidden until setup is finished,
    /// except on the onboarding step where the user tries a dictation and needs to see it.
    public static func isVisible(onboardingCompleted: Bool, onboardingStep: OnboardingStep?) -> Bool {
        onboardingCompleted || onboardingStep == .tryIt
    }
}

/// The pill's size for each phase, in points.
public struct PillSize: Sendable, Equatable {
    public let width: Double
    public let height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    /// - Parameters:
    ///   - hovered: Whether the pointer is over the pill; the resting pill and a minimized
    ///     meeting overlay expand on hover.
    ///   - meetingExpanded: Whether the meeting overlay is pinned open. When `false` and not
    ///     hovered, meeting phases collapse to a compact indicator pill.
    public static func size(
        for phase: PillPhase, hovered: Bool = false, meetingExpanded: Bool = true
    ) -> PillSize {
        if phase.isMeeting, !meetingExpanded, !hovered {
            return PillSize(width: 56, height: 18)
        }
        return switch phase {
        case .resting: hovered ? PillSize(width: 56, height: 18) : PillSize(width: 38, height: 8)
        case .recording(let handsFree): PillSize(width: handsFree ? 124 : 70, height: 24)
        case .processing: PillSize(width: 70, height: 24)
        case .inserted, .cancelled: PillSize(width: 36, height: 24)
        case .nothingHeard: PillSize(width: 128, height: 24)
        case .error(let alert), .attention(let alert):
            PillSize(width: textWidth(alert.message) + (alert.fix == nil ? 52 : 104), height: 26)
        case .meetingRecording(_, let livePreview):
            if let livePreview, !livePreview.isEmpty {
                PillSize(width: 316, height: 44)
            } else {
                PillSize(width: 224, height: 28)
            }
        case .meetingPaused:
            PillSize(width: 224, height: 28)
        case .meetingSaving:
            PillSize(width: 200, height: 28)
        }
    }

    /// Room for a short message at the pill's compact text size.
    private static func textWidth(_ text: String) -> Double {
        min(240, Double(text.count) * 6.2)
    }

    /// The largest size any phase takes; the panel that hosts the pill is this big plus margins.
    public static let maximum = PillSize(width: 360, height: 44)
}

/// A spring, as SwiftUI takes it.
public struct MotionSpring: Sendable, Equatable {
    /// Seconds for one period.
    public let response: Double
    /// 1 is critically damped; lower overshoots.
    public let dampingFraction: Double
}

/// How the pill moves. With Reduce Motion nothing slides, scales or bounces: phases cross-fade and
/// the level shows as steady bars.
public struct PillMotion: Sendable, Equatable {
    /// The spring for size changes between phases; `nil` means change size at once and cross-fade.
    public let resize: MotionSpring?
    /// Seconds for content of the old phase to fade into the new one.
    public let contentFade: Double
    /// Whether the waveform follows input or holds its reference silhouette.
    public let waveformIsLively: Bool
    /// Whether the processing bars travel as a wave, or hold still.
    public let processingTravels: Bool
    /// Whether the check mark is drawn stroke by stroke, or appears.
    public let drawsCheckmark: Bool
    /// Whether an error gives the pill one short sideways shake.
    public let shakesOnError: Bool

    public init(reduceMotion: Bool) {
        let motion = Motion(reduceMotion: reduceMotion)
        if case .spring(let spring) = motion.expressive { resize = spring } else { resize = nil }
        contentFade = reduceMotion ? Motion.settleTime(motion.expressive) : Motion.settleTime(motion.quick)
        waveformIsLively = !reduceMotion
        processingTravels = !reduceMotion
        drawsCheckmark = !reduceMotion
        shakesOnError = !reduceMotion
    }

    /// The live microphone level or a static, recognizable listening arch.
    public func waveformHeights(level: Float, tick: Int) -> [Float] {
        waveformIsLively
            ? Waveform.heights(level: level, tick: tick)
            : Waveform.heights(level: 0.48, tick: 0, lively: false)
    }

    /// A highlight travels across three processing segments. Reduce Motion keeps each segment solid.
    public static func processingOpacities(at seconds: Double, travels: Bool) -> [Double] {
        guard travels else { return [1, 1, 1] }
        let cycle = seconds.truncatingRemainder(dividingBy: 1)
        return (0..<3).map { index in
            let angle = (cycle - Double(index) / 3) * 2 * .pi
            return 0.32 + 0.68 * (0.5 + 0.5 * cos(angle))
        }
    }
}

/// Turns the input level into bar heights for the pill.
public enum Waveform {
    /// The number of bars the pill draws.
    public static let barCount = 9

    /// Bar heights, each 0...1 of the available height.
    /// - Parameters:
    ///   - level: The smoothed input level, 0...1.
    ///   - tick: A counter that advances with each level update; it makes neighbouring bars move
    ///     against each other the way speech does. Ignored when `lively` is false.
    ///   - lively: `false` under Reduce Motion: the bars keep one fixed arch and only its height follows the level.
    public static func heights(level: Float, tick: Int, count: Int = barCount, lively: Bool = true) -> [Float] {
        guard count > 0 else { return [] }
        let level = min(1, max(0, level))
        // Speech rarely passes the upper half of a -60 dBFS meter; stretch it so talking fills the pill.
        let drive = min(1, level * 1.6)
        let middle = Float(count - 1) / 2
        return (0..<count).map { index in
            // An arch: bars in the middle are taller than the ones at the ends.
            let distance = middle > 0 ? abs(Float(index) - middle) / middle : 0
            let arch = 1 - 0.55 * distance * distance
            let wobble = lively ? 0.45 + 0.55 * noise(index: index, tick: tick) : 1
            return max(minimumHeight, min(1, drive * arch * wobble))
        }
    }

    /// The height of a bar when there is no sound: a dot.
    public static let minimumHeight: Float = 0.12

    /// Repeatable noise in 0...1 from a bar index and a tick.
    static func noise(index: Int, tick: Int) -> Float {
        var value = UInt64(truncatingIfNeeded: index &* 73_856_093) ^ UInt64(truncatingIfNeeded: tick &* 19_349_663)
        value ^= value >> 13
        value = value &* 0x9E37_79B9_7F4A_7C15
        value ^= value >> 29
        return Float(value % 1000) / 999
    }
}

// DictationController.swift
// Owns the session state machine and runs the side effects of its
// transitions. Hotkey events arrive here; the UI renders from `state`.
// Audio capture plugs in through `DictationAudioCapture`.

import Observation

/// The seam for audio capture (issue #6). The controller calls it as the
/// session enters and leaves `recording`; the capture implementation is built
/// separately and passed to ``DictationController/init(capture:)``.
@MainActor
public protocol DictationAudioCapture {
    /// Starts capturing. Throwing fails the session with the error's description.
    func beginCapture() throws
    /// Stops capturing and hands the audio to the pipeline.
    /// - Returns: `false` when nothing usable was captured; the session then returns to idle.
    func endCapture() -> Bool
    /// Stops capturing and throws the audio away.
    func discardCapture()
}

/// Stands in until audio capture exists: records nothing, so every dictation ends back at idle.
public struct UnavailableAudioCapture: DictationAudioCapture {
    public init() {}
    public func beginCapture() {}
    public func endCapture() -> Bool { false }
    public func discardCapture() {}
}

/// Drives one dictation at a time from events.
@MainActor
@Observable
public final class DictationController {
    public private(set) var session = DictationSession()

    /// Called after every transition, for logging and for keeping the hotkey listener in step.
    @ObservationIgnored public var onTransition: ((DictationTransition) -> Void)?

    @ObservationIgnored private let capture: any DictationAudioCapture

    public init(capture: any DictationAudioCapture = UnavailableAudioCapture()) {
        self.capture = capture
    }

    /// The current state; the UI renders from this only.
    public var state: DictationState { session.state }

    /// Applies an event and runs the side effects of the transition.
    /// - Returns: `false` when the event is not valid in the current state; nothing happens then.
    @discardableResult
    public func handle(_ event: DictationEvent) -> Bool {
        let before = session.state
        guard session.handle(event) else { return false }
        onTransition?(DictationTransition(from: before, event: event, to: session.state))

        switch (before, event) {
        case (.idle, .startRequested):
            do {
                try capture.beginCapture()
            } catch {
                handle(.failure(reason: String(describing: error)))
            }
        case (.recording, .stopRequested):
            if !capture.endCapture() {
                handle(.cancelRequested)
            }
        case (.recording, .cancelRequested), (.recording, .failure):
            capture.discardCapture()
        default:
            break
        }
        return true
    }
}

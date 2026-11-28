// HotkeyInterpreter.swift
// Turns raw key events and their timing into dictation events: push-to-talk
// and toggle modes, Escape to cancel, debouncing and key-repeat handling.
// Pure and synchronous so the event tap callback can call it without waiting
// on the session or the pipeline.

/// A raw keyboard event, as reported by the system event tap.
public enum HotkeyInput: Sendable, Equatable {
    case keyDown(code: UInt16, modifiers: HotkeyModifiers, isRepeat: Bool)
    case keyUp(code: UInt16)
    /// The set of held modifier keys changed.
    case modifiersChanged(HotkeyModifiers)
}

/// What to do about one key event.
public struct HotkeyDecision: Sendable, Equatable {
    /// Events to apply to the session, in order.
    public var events: [DictationEvent]
    /// Whether the key event should be kept from the focused app.
    public var consume: Bool
    /// The paste-last shortcut was pressed while no dictation is under way.
    public var pasteLast: Bool

    public init(events: [DictationEvent] = [], consume: Bool = false, pasteLast: Bool = false) {
        self.events = events
        self.consume = consume
        self.pasteLast = pasteLast
    }

    /// Let the key event through and do nothing.
    public static let ignore = HotkeyDecision()
}

/// Decides which dictation events a stream of key events produces.
///
/// The interpreter keeps its own prediction of the session state, advanced by
/// the events it emits, so a press and release are handled correctly even when
/// the session has not yet processed the press. The owner corrects the
/// prediction with ``sessionStateChanged(_:)`` whenever the real state changes.
public struct HotkeyInterpreter: Sendable {
    public var configuration: HotkeyConfiguration

    /// The session state the interpreter currently assumes.
    public private(set) var predictedState: DictationState

    private var heldTrigger: HotkeyTrigger?
    private var pressedAt: Double = 0
    /// Whether the held press started the current recording (push-to-talk ends it on release).
    private var pressStartedRecording = false
    private var lastReleaseAt: Double?
    private var modifiers: HotkeyModifiers = []
    /// Keys whose key-down was consumed; their repeats and key-up are consumed too.
    private var consumedKeys: Set<UInt16> = []

    public init(configuration: HotkeyConfiguration = HotkeyConfiguration(), state: DictationState = .idle) {
        self.configuration = configuration
        self.predictedState = state
    }

    /// Corrects the predicted state with the session's real state.
    public mutating func sessionStateChanged(_ state: DictationState) {
        predictedState = state
    }

    /// Handles one key event.
    /// - Parameter time: A monotonic timestamp in seconds.
    public mutating func handle(_ input: HotkeyInput, at time: Double) -> HotkeyDecision {
        switch input {
        case .keyDown(let code, let modifiers, let isRepeat):
            keyDown(code: code, modifiers: modifiers, isRepeat: isRepeat, at: time)
        case .keyUp(let code):
            keyUp(code: code, at: time)
        case .modifiersChanged(let modifiers):
            modifiersChanged(to: modifiers, at: time)
        }
    }

    /// Call when key events may have been missed (the event tap was disabled
    /// or reinstalled). Forgets held keys; a push-to-talk recording whose
    /// release may have been lost is finished rather than left running.
    public mutating func inputInterrupted(at time: Double) -> [DictationEvent] {
        let events = heldTrigger == nil ? [] : release(at: time)
        modifiers = []
        consumedKeys = []
        return events
    }

    // MARK: Key events

    private mutating func keyDown(code: UInt16, modifiers: HotkeyModifiers, isRepeat: Bool, at time: Double)
        -> HotkeyDecision
    {
        if isRepeat || consumedKeys.contains(code) {
            return HotkeyDecision(consume: consumedKeys.contains(code))
        }
        if code == configuration.cancelKeyCode, predictedState == .recording {
            consumedKeys.insert(code)
            return HotkeyDecision(events: emit([.cancelRequested]), consume: true)
        }
        if configuration.pasteLast == .key(code: code, modifiers: modifiers) {
            consumedKeys.insert(code)
            // During a dictation the shortcut is swallowed: two insertions must not overlap.
            return HotkeyDecision(consume: true, pasteLast: predictedState.isResting && heldTrigger == nil)
        }
        if let trigger = configuration.triggers.first(where: { $0 == .key(code: code, modifiers: modifiers) }) {
            consumedKeys.insert(code)
            let events = heldTrigger == nil ? press(trigger, at: time) : []
            return HotkeyDecision(events: events, consume: true)
        }
        // Another key while a modifier-only trigger is held means the modifiers
        // were part of an ordinary shortcut, not a dictation.
        if case .modifiers = heldTrigger, pressStartedRecording, predictedState == .recording {
            pressStartedRecording = false
            return HotkeyDecision(events: emit([.cancelRequested]))
        }
        return .ignore
    }

    private mutating func keyUp(code: UInt16, at time: Double) -> HotkeyDecision {
        let consume = consumedKeys.remove(code) != nil
        if case .key(let heldCode, _) = heldTrigger, heldCode == code {
            return HotkeyDecision(events: release(at: time), consume: consume)
        }
        return HotkeyDecision(consume: consume)
    }

    private mutating func modifiersChanged(to new: HotkeyModifiers, at time: Double) -> HotkeyDecision {
        let old = modifiers
        modifiers = new
        if case .modifiers(let required) = heldTrigger {
            return new.isSuperset(of: required) ? .ignore : HotkeyDecision(events: release(at: time))
        }
        guard heldTrigger == nil else { return .ignore }
        for trigger in configuration.triggers {
            // A press is the moment the exact set becomes held, not the moment
            // an extra modifier is let go.
            if case .modifiers(let required) = trigger, new == required, !old.isSuperset(of: required) {
                return HotkeyDecision(events: press(trigger, at: time))
            }
        }
        return .ignore
    }

    // MARK: Trigger press and release

    private mutating func press(_ trigger: HotkeyTrigger, at time: Double) -> [DictationEvent] {
        heldTrigger = trigger
        pressedAt = time
        pressStartedRecording = false
        if let lastReleaseAt, time - lastReleaseAt < configuration.debounceInterval {
            return []
        }
        switch predictedState {
        case .idle:
            pressStartedRecording = true
            return emit([.startRequested])
        case .failed:
            pressStartedRecording = true
            return emit([.reset, .startRequested])
        case .recording:
            // Toggle mode's second tap; in push-to-talk, a recording whose release was missed.
            return emit([.stopRequested])
        case .processing, .inserting:
            return []
        }
    }

    private mutating func release(at time: Double) -> [DictationEvent] {
        let startedRecording = pressStartedRecording
        heldTrigger = nil
        pressStartedRecording = false
        lastReleaseAt = time
        guard configuration.mode == .pushToTalk, startedRecording, predictedState == .recording else { return [] }
        return emit([time - pressedAt < configuration.minimumHold ? .cancelRequested : .stopRequested])
    }

    private mutating func emit(_ events: [DictationEvent]) -> [DictationEvent] {
        for event in events {
            predictedState = DictationSession.nextState(from: predictedState, on: event) ?? predictedState
        }
        return events
    }
}

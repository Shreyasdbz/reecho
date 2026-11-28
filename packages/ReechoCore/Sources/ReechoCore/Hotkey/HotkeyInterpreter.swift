// HotkeyInterpreter.swift
// Turns raw key events and their timing into dictation events: push-to-talk
// and toggle modes, the double press that locks a recording, Escape to
// cancel, debouncing and key-repeat handling.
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
    /// A double press locked the recording under way: it now carries on with no key held.
    public var locks: Bool

    public init(events: [DictationEvent] = [], consume: Bool = false, pasteLast: Bool = false, locks: Bool = false) {
        self.events = events
        self.consume = consume
        self.pasteLast = pasteLast
        self.locks = locks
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
///
/// Double press (push-to-talk, when `doublePressLocks` is on). The first press starts recording at
/// once, as a hold does. If it is let go within `minimumHold` the recording is kept, not cancelled,
/// for `doublePressInterval`: a second press in that time locks it, and it then runs with no key
/// held until the next press, Escape or a stop from elsewhere. If no second press comes the owner
/// calls ``deadlinePassed(at:)`` at ``pendingDeadline`` and the tap is cancelled as an accidental
/// one. So a double press makes one recording with one start and no cancel in between.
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
    /// Set while a short tap waits for the second press of a double press: when the wait ends.
    public private(set) var pendingDeadline: Double?
    /// The trigger of the tap that is waiting; only the same one pressed again locks.
    private var pendingTrigger: HotkeyTrigger?
    /// Whether the recording under way was locked by a double press.
    public private(set) var isLocked = false
    /// Whether the held press ended a recording that ran with no key held.
    private var pressEndedHandsFree = false
    /// A press before this time is the second half of a double press that ended a locked
    /// recording, and must not start a new one.
    private var ignorePressUntil: Double?

    public init(configuration: HotkeyConfiguration = HotkeyConfiguration(), state: DictationState = .idle) {
        self.configuration = configuration
        self.predictedState = state
    }

    /// Corrects the predicted state with the session's real state.
    public mutating func sessionStateChanged(_ state: DictationState) {
        predictedState = state
        forgetLockUnlessRecording()
    }

    /// Handles one key event.
    /// - Parameter time: A monotonic timestamp in seconds.
    public mutating func handle(_ input: HotkeyInput, at time: Double) -> HotkeyDecision {
        // A wait that ran out before its timer was served ends first, so this event meets an idle session.
        let expired = deadlinePassed(at: time)
        var decision =
            switch input {
            case .keyDown(let code, let modifiers, let isRepeat):
                keyDown(code: code, modifiers: modifiers.standardModifiers, isRepeat: isRepeat, at: time)
            case .keyUp(let code):
                keyUp(code: code, at: time)
            case .modifiersChanged(let modifiers):
                modifiersChanged(to: modifiers, at: time)
            }
        decision.events = expired + decision.events
        return decision
    }

    /// Call at ``pendingDeadline``. A short tap that was not followed by a second press is cancelled.
    /// - Returns: The events to apply; empty when nothing was waiting or the wait is not over.
    public mutating func deadlinePassed(at time: Double) -> [DictationEvent] {
        guard let deadline = pendingDeadline, time >= deadline else { return [] }
        pendingDeadline = nil
        return predictedState == .recording ? emit([.cancelRequested]) : []
    }

    /// Call when key events may have been missed (the event tap was disabled
    /// or reinstalled). Forgets held keys; a push-to-talk recording whose
    /// release may have been lost is finished rather than left running, and a
    /// short tap waiting for a second press is cancelled. A locked recording
    /// carries on: it needs no key.
    public mutating func inputInterrupted(at time: Double) -> [DictationEvent] {
        var events = heldTrigger == nil ? [] : release(at: time)
        if pendingDeadline != nil {
            pendingDeadline = nil
            if predictedState == .recording { events += emit([.cancelRequested]) }
        }
        modifiers = []
        consumedKeys = []
        ignorePressUntil = nil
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
            var decision = heldTrigger == nil ? press(trigger, at: time) : HotkeyDecision()
            decision.consume = true
            return decision
        }
        // Another key while a modifier-only trigger is held means the modifiers
        // were part of an ordinary shortcut, not a dictation.
        if predictedState == .recording,
            pressStartedRecording && heldTrigger?.isModifierOnly == true
                || pendingDeadline != nil && pendingTrigger?.isModifierOnly == true
        {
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
            if case .modifiers(let required) = trigger, new.standardModifiers == required.standardModifiers,
                new.isSuperset(of: required), !old.isSuperset(of: required)
            {
                return press(trigger, at: time)
            }
        }
        return .ignore
    }

    // MARK: Trigger press and release

    private mutating func press(_ trigger: HotkeyTrigger, at time: Double) -> HotkeyDecision {
        heldTrigger = trigger
        pressStartedRecording = false
        pressEndedHandsFree = false
        let bounced = lastReleaseAt.map { time - $0 < configuration.debounceInterval } ?? false
        if pendingDeadline != nil, predictedState == .recording {
            pendingDeadline = nil
            if bounced {
                // The key bounced during a hold: the hold carries on from its first press.
                pressStartedRecording = true
                return HotkeyDecision()
            }
            if trigger == pendingTrigger {
                isLocked = true
                return HotkeyDecision(locks: true)
            }
            // Another shortcut is not a second press: the tap ends as an accidental one and this
            // press starts its own recording.
            pressedAt = time
            pressStartedRecording = true
            return HotkeyDecision(events: emit([.cancelRequested, .startRequested]))
        }
        pressedAt = time
        if bounced { return HotkeyDecision() }
        if let until = ignorePressUntil {
            ignorePressUntil = nil
            if time < until { return HotkeyDecision() }
        }
        switch predictedState {
        case .idle:
            pressStartedRecording = true
            return HotkeyDecision(events: emit([.startRequested]))
        case .failed:
            pressStartedRecording = true
            return HotkeyDecision(events: emit([.reset, .startRequested]))
        case .recording:
            // The press that ends a locked recording or one started from the pill; toggle mode's
            // second tap; in push-to-talk, a recording whose release was missed.
            pressEndedHandsFree = true
            return HotkeyDecision(events: emit([.stopRequested]))
        case .processing, .inserting:
            return HotkeyDecision()
        }
    }

    private mutating func release(at time: Double) -> [DictationEvent] {
        let startedRecording = pressStartedRecording
        let endedHandsFree = pressEndedHandsFree
        let trigger = heldTrigger
        heldTrigger = nil
        pressStartedRecording = false
        pressEndedHandsFree = false
        lastReleaseAt = time
        guard configuration.mode == .pushToTalk else { return [] }
        let isTap = time - pressedAt < configuration.minimumHold
        if endedHandsFree, isTap, configuration.doublePressLocks {
            // Ending with a double press: its second press must not start a new recording.
            ignorePressUntil = time + configuration.doublePressInterval
        }
        guard startedRecording, predictedState == .recording else { return [] }
        guard isTap else { return emit([.stopRequested]) }
        if configuration.doublePressLocks {
            pendingDeadline = time + configuration.doublePressInterval
            pendingTrigger = trigger
            return []
        }
        return emit([.cancelRequested])
    }

    private mutating func emit(_ events: [DictationEvent]) -> [DictationEvent] {
        for event in events {
            predictedState = DictationSession.nextState(from: predictedState, on: event) ?? predictedState
        }
        forgetLockUnlessRecording()
        return events
    }

    /// A lock, and a tap waiting to become one, belong to one recording and end with it.
    private mutating func forgetLockUnlessRecording() {
        guard predictedState != .recording else { return }
        pendingDeadline = nil
        isLocked = false
    }
}

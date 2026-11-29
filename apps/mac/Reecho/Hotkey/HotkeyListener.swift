// HotkeyListener.swift
// The global key event tap. It runs on its own thread with its own run loop
// and never waits on the main thread or the pipeline: each key event is
// decided synchronously by `HotkeyInterpreter` and the resulting dictation
// events are handed off without blocking. All decision logic is in ReechoCore.
//
// A tap whose permission was withdrawn must not stay installed: the window
// server keeps routing the session's input through an active tap the process
// may no longer hold, and keyboard and mouse input stop reaching every app
// (issue #30). The tap reports nothing when that happens and
// `AXIsProcessTrusted()` goes on returning `true` in the running process, so
// `probeAccess()` asks the only way that tells the truth, by creating a tap,
// and `HotkeyTapPolicy` decides from the answer.

import CoreGraphics
import Foundation
import IOKit.hidsystem
import ReechoCore
import os

final class HotkeyListener: Sendable {
    private struct State {
        var interpreter: HotkeyInterpreter
        var tap: CFMachPort?
        /// The kind of tap installed; `.missing` for none.
        var installed = HotkeyPermissionState.missing
        /// Counts installed taps, so a thread started for a replaced tap exits.
        var generation = 0
        var runLoop: CFRunLoop?
        /// Batches handed to `onEvents` that the owner has not applied yet. While there are any,
        /// the session's state is older than the interpreter's prediction and must not replace it.
        var unapplied = 0
        var bindingsSuspended = false
    }

    private let state: OSAllocatedUnfairLock<State>
    private let onEvents: @Sendable ([DictationEvent], _ locks: Bool) -> Void
    private let onPasteLast: @Sendable () -> Void
    private let onTapRemoved: @Sendable () -> Void

    /// - Parameters:
    ///   - onEvents: Called on the listener thread, or on a timer queue when a short tap ran out
    ///     of time to become a double press, always in the order the batches were decided; must
    ///     return without blocking. `locks` says a double press locked the recording under way.
    ///     The owner calls ``batchApplied(sessionState:)`` after applying each batch.
    ///   - onPasteLast: Called on the listener thread when the paste-last shortcut is pressed; must
    ///     return without blocking.
    ///   - onTapRemoved: Called on the listener thread after the listener removed its own tap because
    ///     the system switched it off and would not allow it again; must return without blocking.
    init(
        configuration: HotkeyConfiguration,
        onEvents: @escaping @Sendable ([DictationEvent], _ locks: Bool) -> Void,
        onPasteLast: @escaping @Sendable () -> Void,
        onTapRemoved: @escaping @Sendable () -> Void
    ) {
        self.state = OSAllocatedUnfairLock(
            uncheckedState: State(interpreter: HotkeyInterpreter(configuration: configuration))
        )
        self.onEvents = onEvents
        self.onPasteLast = onPasteLast
        self.onTapRemoved = onTapRemoved
    }

    /// The events the tap asks for.
    private static let eventMask: CGEventMask = [CGEventType.keyDown, .keyUp, .flagsChanged]
        .reduce(0) { $0 | (1 << CGEventMask($1.rawValue)) }

    /// What the system would let this process do with key events right now.
    ///
    /// The answer comes from creating a tap like the real one (same event mask, since the system
    /// decides per kind of event) and discarding it: creation fails from the moment the permission
    /// is withdrawn and succeeds from the moment it is granted, while the trust flag read by a
    /// running process was seen stale in both directions. A probe tap is switched off and
    /// invalidated in the same call and is never added to a run loop. The listen-only probe is
    /// tried only once the system says listening was granted, so that probing never raises a
    /// permission dialog.
    static func probeAccess() -> HotkeyAccess {
        func canCreate(_ options: CGEventTapOptions) -> Bool {
            guard
                let probe = CGEvent.tapCreate(
                    tap: .cgSessionEventTap, place: .tailAppendEventTap, options: options,
                    eventsOfInterest: eventMask,
                    callback: { _, _, event, _ in Unmanaged.passUnretained(event) }, userInfo: nil)
            else { return false }
            CGEvent.tapEnable(tap: probe, enable: false)
            CFMachPortInvalidate(probe)
            return true
        }
        let canConsume = canCreate(.defaultTap)
        return HotkeyAccess(
            canConsume: canConsume,
            canObserve: canConsume || (CGPreflightListenEventAccess() && canCreate(.listenOnly)))
    }

    /// Installs the event tap and starts the listener thread.
    /// - Returns: The access the system gave: `.granted` for a tap that can
    ///   consume events, `.listenOnly` for an observing tap, `.missing` when
    ///   no tap could be created (the listener is then not running).
    func start() -> HotkeyPermissionState {
        stop()
        let mask = Self.eventMask
        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        var permission = HotkeyPermissionState.missing
        var created: CFMachPort?
        for (options, result) in [
            (CGEventTapOptions.defaultTap, HotkeyPermissionState.granted), (.listenOnly, .listenOnly),
        ] {
            created = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: options,
                eventsOfInterest: mask,
                callback: hotkeyTapCallback,
                userInfo: userInfo
            )
            if created != nil {
                permission = result
                break
            }
        }
        guard let tap = created else { return .missing }

        let generation = state.withLockUnchecked { state in
            state.tap = tap
            state.installed = permission
            state.generation += 1
            publish(HotkeyDecision(events: state.interpreter.inputInterrupted(at: Self.now())), in: &state)
            return state.generation
        }

        let thread = Thread { [state] in
            let runLoop = CFRunLoopGetCurrent()
            let installed = state.withLockUnchecked { state in
                guard state.generation == generation, let tap = state.tap else { return false }
                CFRunLoopAddSource(runLoop, CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0), .commonModes)
                state.runLoop = runLoop
                return true
            }
            if installed { CFRunLoopRun() }
        }
        thread.name = "app.reecho.hotkey"
        thread.qualityOfService = .userInteractive
        thread.start()
        return permission
    }

    /// Removes the event tap and ends the listener thread.
    func stop() {
        let (tap, runLoop) = state.withLockUnchecked { state in
            defer {
                state.tap = nil
                state.installed = .missing
                state.runLoop = nil
            }
            return (state.tap, state.runLoop)
        }
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let runLoop { CFRunLoopStop(runLoop) }
    }

    /// Keeps the interpreter's predicted state in step with the session. A state reported while
    /// batches are still on their way to the session is out of date; the last
    /// ``batchApplied(sessionState:)`` brings the current one.
    func sessionStateChanged(_ sessionState: DictationState) {
        state.withLockUnchecked { state in
            if state.unapplied == 0 { state.interpreter.sessionStateChanged(sessionState) }
        }
    }

    /// Call after applying one batch from `onEvents`, with the session's state.
    func batchApplied(sessionState: DictationState) {
        state.withLockUnchecked { state in
            state.unapplied = max(0, state.unapplied - 1)
            if state.unapplied == 0 { state.interpreter.sessionStateChanged(sessionState) }
        }
    }

    /// Hands a decision's events to the owner. Called with the state locked, so batches leave in
    /// the order the interpreter decided them.
    private func publish(_ decision: HotkeyDecision, in state: inout State) {
        guard !decision.events.isEmpty || decision.locks else { return }
        state.unapplied += 1
        onEvents(decision.events, decision.locks)
    }

    /// Applies new hotkey settings.
    func update(configuration: HotkeyConfiguration) {
        state.withLockUnchecked { $0.interpreter.configuration = configuration }
    }

    /// Yields global bindings during shortcut recording and other audio sessions.
    func suspendBindings(_ suspended: Bool) {
        state.withLockUnchecked { state in
            guard state.bindingsSuspended != suspended else { return }
            state.bindingsSuspended = suspended
            if suspended {
                publish(HotkeyDecision(events: state.interpreter.inputInterrupted(at: Self.now())), in: &state)
            }
        }
    }

    /// Handles one tapped event. Returns whether to keep it from the focused app.
    fileprivate func handle(type: CGEventType, event: CGEvent) -> Bool {
        // Reecho's own insertion events are not the user's keys.
        if event.getIntegerValueField(.eventSourceUserData) == SyntheticKeys.marker { return false }
        let time = Double(event.timestamp) / 1_000_000_000
        let decision: HotkeyDecision
        var deadline: Double?
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // The system switched the tap off; assume key events were lost. Switch it back on only if
            // the system would still allow this tap, otherwise take it out of the event stream.
            let (tap, installed) = state.withLockUnchecked { state in
                publish(HotkeyDecision(events: state.interpreter.inputInterrupted(at: Self.now())), in: &state)
                return (state.tap, state.installed)
            }
            switch HotkeyTapPolicy.actionWhenDisabled(installed: installed, access: Self.probeAccess()) {
            case .keep:
                if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            case .remove, .install:
                // Only if the disabled tap is still the installed one; a newer tap is not this one's to remove.
                let current = state.withLockUnchecked { $0.tap }
                if let tap, let current, current === tap {
                    stop()
                    onTapRemoved()
                }
            }
            decision = HotkeyDecision()
        case .keyDown, .keyUp, .flagsChanged:
            let input = Self.input(type: type, event: event)
            (decision, deadline) = state.withLockUnchecked { state in
                guard !state.bindingsSuspended else { return (.ignore, nil) }
                let before = state.interpreter.pendingDeadline
                let decision = state.interpreter.handle(input, at: time)
                let after = state.interpreter.pendingDeadline
                publish(decision, in: &state)
                return (decision, after == before ? nil : after)
            }
        default:
            return false
        }
        if let deadline { expire(at: deadline) }
        if decision.pasteLast { onPasteLast() }
        return decision.consume
    }

    /// Ends the wait for the second press of a double press when its time is up. The interpreter
    /// ignores the call if a second press came, or if a newer wait replaced this one.
    private func expire(at deadline: Double) {
        let delay = max(0, deadline - Self.now()) + 0.002
        DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + delay) { [self] in
            state.withLockUnchecked { state in
                let events = state.interpreter.deadlinePassed(at: max(deadline, Self.now()))
                publish(HotkeyDecision(events: events), in: &state)
            }
        }
    }

    static func input(type: CGEventType, event: CGEvent) -> HotkeyInput {
        let code = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
        let modifiers = modifiers(from: event.flags)
        switch type {
        case .keyDown:
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            return .keyDown(code: code, modifiers: modifiers, isRepeat: isRepeat)
        case .keyUp:
            return .keyUp(code: code)
        default:
            return .modifiersChanged(modifiers)
        }
    }

    private static func modifiers(from flags: CGEventFlags) -> HotkeyModifiers {
        var modifiers: HotkeyModifiers = []
        if flags.contains(.maskCommand) { modifiers.insert(.command) }
        if flags.contains(.maskAlternate) { modifiers.insert(.option) }
        if flags.contains(.maskControl) { modifiers.insert(.control) }
        if flags.contains(.maskShift) { modifiers.insert(.shift) }
        if flags.contains(.maskSecondaryFn) { modifiers.insert(.function) }
        if modifiers.contains(.command), flags.rawValue & UInt64(NX_DEVICERCMDKEYMASK) != 0 {
            modifiers.insert(.rightCommand)
        }
        if modifiers.contains(.option), flags.rawValue & UInt64(NX_DEVICERALTKEYMASK) != 0 {
            modifiers.insert(.rightOption)
        }
        if modifiers.contains(.control), flags.rawValue & UInt64(NX_DEVICERCTLKEYMASK) != 0 {
            modifiers.insert(.rightControl)
        }
        if modifiers.contains(.shift), flags.rawValue & UInt64(NX_DEVICERSHIFTKEYMASK) != 0 {
            modifiers.insert(.rightShift)
        }
        return modifiers
    }

    /// Seconds since boot, the same clock as `CGEvent.timestamp`.
    private static func now() -> Double {
        Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1_000_000_000
    }
}

private func hotkeyTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let listener = Unmanaged<HotkeyListener>.fromOpaque(userInfo).takeUnretainedValue()
    return listener.handle(type: type, event: event) ? nil : Unmanaged.passUnretained(event)
}

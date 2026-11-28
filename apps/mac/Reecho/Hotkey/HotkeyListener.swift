// HotkeyListener.swift
// The global key event tap. It runs on its own thread with its own run loop
// and never waits on the main thread or the pipeline: each key event is
// decided synchronously by `HotkeyInterpreter` and the resulting dictation
// events are handed off without blocking. All decision logic is in ReechoCore.

import CoreGraphics
import Foundation
import ReechoCore
import os

final class HotkeyListener: Sendable {
    private struct State {
        var interpreter: HotkeyInterpreter
        var tap: CFMachPort?
        /// Counts installed taps, so a thread started for a replaced tap exits.
        var generation = 0
        var runLoop: CFRunLoop?
    }

    private let state: OSAllocatedUnfairLock<State>
    private let onEvents: @Sendable ([DictationEvent], _ locks: Bool) -> Void
    private let onPasteLast: @Sendable () -> Void

    /// - Parameters:
    ///   - onEvents: Called on the listener thread, or on a timer queue when a short tap ran out
    ///     of time to become a double press; must return without blocking. `locks` says a double
    ///     press locked the recording under way.
    ///   - onPasteLast: Called on the listener thread when the paste-last shortcut is pressed; must
    ///     return without blocking.
    init(
        configuration: HotkeyConfiguration,
        onEvents: @escaping @Sendable ([DictationEvent], _ locks: Bool) -> Void,
        onPasteLast: @escaping @Sendable () -> Void
    ) {
        self.state = OSAllocatedUnfairLock(
            uncheckedState: State(interpreter: HotkeyInterpreter(configuration: configuration))
        )
        self.onEvents = onEvents
        self.onPasteLast = onPasteLast
    }

    /// Installs the event tap and starts the listener thread.
    /// - Returns: The access the system gave: `.granted` for a tap that can
    ///   consume events, `.listenOnly` for an observing tap, `.missing` when
    ///   no tap could be created (the listener is then not running).
    func start() -> HotkeyPermissionState {
        stop()
        let mask: CGEventMask = [CGEventType.keyDown, .keyUp, .flagsChanged]
            .reduce(0) { $0 | (1 << CGEventMask($1.rawValue)) }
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

        let (generation, interrupted) = state.withLockUnchecked { state in
            state.tap = tap
            state.generation += 1
            return (state.generation, state.interpreter.inputInterrupted(at: Self.now()))
        }
        if !interrupted.isEmpty { onEvents(interrupted, false) }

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

    /// Keeps the interpreter's predicted state in step with the session.
    func sessionStateChanged(_ sessionState: DictationState) {
        state.withLockUnchecked { $0.interpreter.sessionStateChanged(sessionState) }
    }

    /// Applies new hotkey settings.
    func update(configuration: HotkeyConfiguration) {
        state.withLockUnchecked { $0.interpreter.configuration = configuration }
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
            // The system switched the tap off; switch it back on and assume key events were lost.
            let (tap, events) = state.withLockUnchecked { ($0.tap, $0.interpreter.inputInterrupted(at: Self.now())) }
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            decision = HotkeyDecision(events: events)
        case .keyDown, .keyUp, .flagsChanged:
            let input = Self.input(type: type, event: event)
            (decision, deadline) = state.withLockUnchecked { state in
                let before = state.interpreter.pendingDeadline
                let decision = state.interpreter.handle(input, at: time)
                let after = state.interpreter.pendingDeadline
                return (decision, after == before ? nil : after)
            }
        default:
            return false
        }
        if !decision.events.isEmpty || decision.locks { onEvents(decision.events, decision.locks) }
        if let deadline { expire(at: deadline) }
        if decision.pasteLast { onPasteLast() }
        return decision.consume
    }

    /// Ends the wait for the second press of a double press when its time is up. The interpreter
    /// ignores the call if a second press came, or if a newer wait replaced this one.
    private func expire(at deadline: Double) {
        let delay = max(0, deadline - Self.now()) + 0.002
        DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + delay) { [state, onEvents] in
            let events = state.withLockUnchecked { $0.interpreter.deadlinePassed(at: max(deadline, Self.now())) }
            if !events.isEmpty { onEvents(events, false) }
        }
    }

    private static func input(type: CGEventType, event: CGEvent) -> HotkeyInput {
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

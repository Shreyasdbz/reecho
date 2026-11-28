import Testing

@testable import ReechoCore

@Suite struct HotkeyInterpreterTests {
    private static let space: UInt16 = 49
    private static let escape = HotkeyConfiguration.escapeKeyCode
    private static let keyTrigger = HotkeyTrigger.key(code: space, modifiers: .option)

    private func interpreter(
        _ mode: HotkeyMode,
        triggers: [HotkeyTrigger] = [.modifiers(.function), .modifiers([.control, .option])],
        state: DictationState = .idle
    ) -> HotkeyInterpreter {
        HotkeyInterpreter(configuration: HotkeyConfiguration(triggers: triggers, mode: mode), state: state)
    }

    // MARK: Push-to-talk

    @Test func holdStartsAndReleaseStops() {
        var hotkey = interpreter(.pushToTalk)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 0).events == [.startRequested])
        #expect(hotkey.predictedState == .recording)
        #expect(hotkey.handle(.modifiersChanged([]), at: 1).events == [.stopRequested])
        #expect(hotkey.predictedState == .processing)
    }

    @Test func releaseIsHandledBeforeTheSessionCatchesUp() {
        // The session never reports back; the prediction alone must carry press and release.
        var hotkey = interpreter(.pushToTalk)
        _ = hotkey.handle(.modifiersChanged(.function), at: 0)
        #expect(hotkey.handle(.modifiersChanged([]), at: 0.5) == HotkeyDecision(events: [.stopRequested]))
    }

    @Test func accidentalTapCancelsOnceNoSecondPressCame() {
        var hotkey = interpreter(.pushToTalk)
        _ = hotkey.handle(.modifiersChanged(.function), at: 0)
        // The tap is kept for the double-press interval: nothing is cancelled on release.
        #expect(hotkey.handle(.modifiersChanged([]), at: 0.1) == .ignore)
        #expect(hotkey.predictedState == .recording)
        #expect(hotkey.pendingDeadline == 0.1 + hotkey.configuration.doublePressInterval)
        #expect(hotkey.deadlinePassed(at: 0.3).isEmpty)
        #expect(hotkey.deadlinePassed(at: 0.4) == [.cancelRequested])
        #expect(hotkey.predictedState == .idle)
        #expect(hotkey.pendingDeadline == nil)
        #expect(hotkey.deadlinePassed(at: 0.5).isEmpty)
    }

    @Test func accidentalTapCancelsAtOnceWithoutDoublePress() {
        var configuration = HotkeyConfiguration()
        configuration.doublePressLocks = false
        var hotkey = HotkeyInterpreter(configuration: configuration)
        _ = hotkey.handle(.modifiersChanged(.function), at: 0)
        #expect(hotkey.handle(.modifiersChanged([]), at: 0.1).events == [.cancelRequested])
        #expect(hotkey.predictedState == .idle)
        #expect(hotkey.pendingDeadline == nil)
        // A second tap is a second accidental tap, not a lock.
        #expect(hotkey.handle(.modifiersChanged(.function), at: 0.2).events == [.startRequested])
        #expect(!hotkey.isLocked)
    }

    // MARK: Double press

    /// Taps the trigger twice; the recording is locked afterwards, with nothing held.
    private func locked(at time: Double = 0) -> HotkeyInterpreter {
        var hotkey = interpreter(.pushToTalk)
        _ = hotkey.handle(.modifiersChanged(.function), at: time)
        _ = hotkey.handle(.modifiersChanged([]), at: time + 0.08)
        _ = hotkey.handle(.modifiersChanged(.function), at: time + 0.2)
        _ = hotkey.handle(.modifiersChanged([]), at: time + 0.28)
        return hotkey
    }

    @Test func doublePressLocksOneRecording() {
        var hotkey = interpreter(.pushToTalk)
        // One start, no cancel and no second start: the first tap is neither dropped nor repeated.
        #expect(hotkey.handle(.modifiersChanged(.function), at: 0).events == [.startRequested])
        #expect(hotkey.handle(.modifiersChanged([]), at: 0.08) == .ignore)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 0.2) == HotkeyDecision(locks: true))
        #expect(hotkey.isLocked)
        #expect(hotkey.pendingDeadline == nil)
        #expect(hotkey.handle(.modifiersChanged([]), at: 0.28) == .ignore)
        // Nothing is held and the recording carries on, however long.
        #expect(hotkey.deadlinePassed(at: 60).isEmpty)
        #expect(hotkey.predictedState == .recording)
    }

    @Test func anotherShortcutAfterATapIsNotASecondPress() {
        var hotkey = interpreter(.pushToTalk)
        _ = hotkey.handle(.modifiersChanged(.function), at: 0)
        _ = hotkey.handle(.modifiersChanged([]), at: 0.1)
        _ = hotkey.handle(.modifiersChanged(.control), at: 0.15)
        // The tap is dropped and the other shortcut starts its own hold.
        let pressed = hotkey.handle(.modifiersChanged([.control, .option]), at: 0.2)
        #expect(pressed == HotkeyDecision(events: [.cancelRequested, .startRequested]))
        #expect(!hotkey.isLocked)
        #expect(hotkey.pendingDeadline == nil)
        #expect(hotkey.handle(.modifiersChanged([]), at: 1).events == [.stopRequested])
    }

    @Test func secondPressMayBeHeld() {
        var hotkey = interpreter(.pushToTalk)
        _ = hotkey.handle(.modifiersChanged(.function), at: 0)
        _ = hotkey.handle(.modifiersChanged([]), at: 0.08)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 0.2).locks)
        // Letting go late does not end a locked recording, and another key does not cancel it.
        #expect(hotkey.handle(.keyDown(code: 123, modifiers: .function, isRepeat: false), at: 1) == .ignore)
        #expect(hotkey.handle(.modifiersChanged([]), at: 2) == .ignore)
        #expect(hotkey.isLocked)
    }

    @Test func singlePressEndsALockedRecording() {
        var hotkey = locked()
        #expect(hotkey.handle(.modifiersChanged(.function), at: 5).events == [.stopRequested])
        #expect(!hotkey.isLocked)
        #expect(hotkey.handle(.modifiersChanged([]), at: 6) == .ignore)
        // A long press ended it, so the next press is a new dictation.
        hotkey.sessionStateChanged(.idle)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 6.1).events == [.startRequested])
    }

    @Test func doublePressEndsALockedRecordingWithoutStartingAnother() {
        var hotkey = locked()
        #expect(hotkey.handle(.modifiersChanged(.function), at: 5).events == [.stopRequested])
        #expect(hotkey.handle(.modifiersChanged([]), at: 5.08) == .ignore)
        // The session may already be idle again (nothing was said) when the second press lands.
        hotkey.sessionStateChanged(.idle)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 5.2) == .ignore)
        #expect(hotkey.handle(.modifiersChanged([]), at: 5.28) == .ignore)
        #expect(hotkey.predictedState == .idle)
        #expect(hotkey.pendingDeadline == nil)
        // Only that one press is swallowed.
        #expect(hotkey.handle(.modifiersChanged(.function), at: 5.4).events == [.startRequested])
    }

    @Test func pressLongAfterEndingALockStartsANewRecording() {
        var hotkey = locked()
        _ = hotkey.handle(.modifiersChanged(.function), at: 5)
        _ = hotkey.handle(.modifiersChanged([]), at: 5.08)
        hotkey.sessionStateChanged(.idle)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 6).events == [.startRequested])
    }

    @Test func escapeCancelsALockedRecordingAndAWaitingTap() {
        var hotkey = locked()
        let escape = hotkey.handle(.keyDown(code: Self.escape, modifiers: [], isRepeat: false), at: 3)
        #expect(escape == HotkeyDecision(events: [.cancelRequested], consume: true))
        #expect(!hotkey.isLocked)

        var waiting = interpreter(.pushToTalk)
        _ = waiting.handle(.modifiersChanged(.function), at: 0)
        _ = waiting.handle(.modifiersChanged([]), at: 0.08)
        let cancelled = waiting.handle(.keyDown(code: Self.escape, modifiers: [], isRepeat: false), at: 0.1)
        #expect(cancelled.events == [.cancelRequested])
        #expect(waiting.pendingDeadline == nil)
        #expect(waiting.deadlinePassed(at: 1).isEmpty)
    }

    @Test func aStopFromElsewhereEndsTheLock() {
        // The pill's stop button, or a failure, moves the session; the lock goes with the recording.
        var hotkey = locked()
        hotkey.sessionStateChanged(.processing)
        #expect(!hotkey.isLocked)
        hotkey.sessionStateChanged(.idle)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 9).events == [.startRequested])
        #expect(hotkey.handle(.modifiersChanged([]), at: 10).events == [.stopRequested])
    }

    @Test func aFailedStartIsNotLocked() {
        // No microphone: the session fails while the keys of a double press are still arriving.
        var hotkey = interpreter(.pushToTalk)
        _ = hotkey.handle(.modifiersChanged(.function), at: 0)
        _ = hotkey.handle(.modifiersChanged([]), at: 0.08)
        hotkey.sessionStateChanged(.failed(reason: "No microphone found"))
        #expect(hotkey.pendingDeadline == nil)
        let second = hotkey.handle(.modifiersChanged(.function), at: 0.2)
        #expect(second == HotkeyDecision(events: [.reset, .startRequested]))
        #expect(!hotkey.isLocked)
    }

    @Test func slowSecondPressIsANewRecording() {
        var hotkey = interpreter(.pushToTalk)
        _ = hotkey.handle(.modifiersChanged(.function), at: 0)
        _ = hotkey.handle(.modifiersChanged([]), at: 0.08)
        // The wait ran out but its timer has not been served: the tap is cancelled first.
        let second = hotkey.handle(.modifiersChanged(.function), at: 0.5)
        #expect(second.events == [.cancelRequested, .startRequested])
        #expect(!second.locks)
        #expect(hotkey.handle(.modifiersChanged([]), at: 1.5).events == [.stopRequested])
    }

    @Test func aHoldIsNeverTakenForATap() {
        var hotkey = interpreter(.pushToTalk)
        _ = hotkey.handle(.modifiersChanged(.function), at: 0)
        #expect(hotkey.handle(.modifiersChanged([]), at: 0.25).events == [.stopRequested])
        #expect(hotkey.pendingDeadline == nil)
        // A press while that dictation is processing does nothing, as before.
        #expect(hotkey.handle(.modifiersChanged(.function), at: 0.3) == .ignore)
        #expect(!hotkey.isLocked)
    }

    @Test func bounceDuringAHoldDoesNotLockOrCancel() {
        var hotkey = interpreter(.pushToTalk)
        _ = hotkey.handle(.modifiersChanged(.function), at: 0)
        #expect(hotkey.handle(.modifiersChanged([]), at: 0.1) == .ignore)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 0.12) == .ignore)
        #expect(!hotkey.isLocked)
        #expect(hotkey.deadlinePassed(at: 1).isEmpty)
        // The hold counts from the first press.
        #expect(hotkey.handle(.modifiersChanged([]), at: 1.5).events == [.stopRequested])
    }

    @Test func doublePressWorksWithAKeyTrigger() {
        var hotkey = interpreter(.pushToTalk, triggers: [Self.keyTrigger])
        let down = HotkeyInput.keyDown(code: Self.space, modifiers: .option, isRepeat: false)
        #expect(hotkey.handle(down, at: 0) == HotkeyDecision(events: [.startRequested], consume: true))
        #expect(hotkey.handle(.keyUp(code: Self.space), at: 0.08) == HotkeyDecision(consume: true))
        #expect(hotkey.handle(down, at: 0.2) == HotkeyDecision(consume: true, locks: true))
        #expect(hotkey.handle(.keyUp(code: Self.space), at: 0.28) == HotkeyDecision(consume: true))
        #expect(hotkey.handle(down, at: 4) == HotkeyDecision(events: [.stopRequested], consume: true))
    }

    @Test func toggleModeHasNoDoublePress() {
        var hotkey = interpreter(.toggle)
        _ = hotkey.handle(.modifiersChanged(.function), at: 0)
        #expect(hotkey.handle(.modifiersChanged([]), at: 0.08) == .ignore)
        #expect(hotkey.pendingDeadline == nil)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 0.2).events == [.stopRequested])
        #expect(!hotkey.isLocked)
    }

    @Test func interruptedInputCancelsAWaitingTapAndKeepsALock() {
        var waiting = interpreter(.pushToTalk)
        _ = waiting.handle(.modifiersChanged(.function), at: 0)
        _ = waiting.handle(.modifiersChanged([]), at: 0.08)
        #expect(waiting.inputInterrupted(at: 0.1) == [.cancelRequested])
        #expect(waiting.pendingDeadline == nil)

        // A tap still held when the keys were lost may never report its release.
        var held = interpreter(.pushToTalk)
        _ = held.handle(.modifiersChanged(.function), at: 0)
        #expect(held.inputInterrupted(at: 0.1) == [.cancelRequested])

        var hotkey = locked()
        #expect(hotkey.inputInterrupted(at: 3).isEmpty)
        #expect(hotkey.isLocked)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 4).events == [.stopRequested])
    }

    @Test func fallbackChordWorksAndNeedsTheExactSet() {
        var hotkey = interpreter(.pushToTalk)
        #expect(hotkey.handle(.modifiersChanged(.control), at: 0) == .ignore)
        #expect(hotkey.handle(.modifiersChanged([.control, .option]), at: 0.1).events == [.startRequested])
        // An extra modifier keeps the trigger held.
        #expect(hotkey.handle(.modifiersChanged([.control, .option, .shift]), at: 0.5) == .ignore)
        #expect(hotkey.handle(.modifiersChanged(.control), at: 1).events == [.stopRequested])
        #expect(hotkey.handle(.modifiersChanged([]), at: 1.1) == .ignore)
    }

    @Test func droppingAnExtraModifierIsNotAPress() {
        var hotkey = interpreter(.pushToTalk)
        _ = hotkey.handle(.modifiersChanged([.function, .shift]), at: 0)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 0.1) == .ignore)
        #expect(hotkey.predictedState == .idle)
    }

    @Test func otherKeyWhileModifierTriggerHeldCancels() {
        var hotkey = interpreter(.pushToTalk)
        _ = hotkey.handle(.modifiersChanged(.function), at: 0)
        let arrow = hotkey.handle(.keyDown(code: 123, modifiers: .function, isRepeat: false), at: 0.3)
        #expect(arrow == HotkeyDecision(events: [.cancelRequested], consume: false))
        #expect(hotkey.handle(.keyDown(code: 123, modifiers: .function, isRepeat: false), at: 0.4) == .ignore)
        #expect(hotkey.handle(.modifiersChanged([]), at: 1) == .ignore)
    }

    @Test func pressWhileRecordingWithoutHeldTriggerStops() {
        // A recording whose release was missed ends on the next press, and that release does nothing.
        var hotkey = interpreter(.pushToTalk, state: .recording)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 0).events == [.stopRequested])
        #expect(hotkey.handle(.modifiersChanged([]), at: 1) == .ignore)
    }

    // MARK: Toggle

    @Test func tapStartsAndSecondTapStops() {
        var hotkey = interpreter(.toggle)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 0).events == [.startRequested])
        #expect(hotkey.handle(.modifiersChanged([]), at: 0.1) == .ignore)
        #expect(hotkey.predictedState == .recording)
        // Keys typed between the taps do not cancel.
        #expect(hotkey.handle(.keyDown(code: 0, modifiers: [], isRepeat: false), at: 1) == .ignore)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 2).events == [.stopRequested])
        #expect(hotkey.handle(.modifiersChanged([]), at: 2.1) == .ignore)
        #expect(hotkey.predictedState == .processing)
    }

    @Test func bounceAfterReleaseIsDebounced() {
        var hotkey = interpreter(.toggle)
        _ = hotkey.handle(.modifiersChanged(.function), at: 0)
        _ = hotkey.handle(.modifiersChanged([]), at: 0.1)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 0.12) == .ignore)
        #expect(hotkey.handle(.modifiersChanged([]), at: 0.13) == .ignore)
        #expect(hotkey.predictedState == .recording)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 0.5).events == [.stopRequested])
    }

    // MARK: Key triggers and key repeat

    @Test(arguments: HotkeyMode.allCases)
    func keyTriggerIsConsumedAndRepeatsAreIgnored(mode: HotkeyMode) {
        var hotkey = interpreter(mode, triggers: [Self.keyTrigger])
        let down = hotkey.handle(.keyDown(code: Self.space, modifiers: .option, isRepeat: false), at: 0)
        #expect(down == HotkeyDecision(events: [.startRequested], consume: true))
        for time in [0.5, 0.6] {
            let again = hotkey.handle(.keyDown(code: Self.space, modifiers: .option, isRepeat: true), at: time)
            #expect(again == HotkeyDecision(consume: true))
        }
        // A second key-down without the repeat flag is still not a new press.
        let duplicate = hotkey.handle(.keyDown(code: Self.space, modifiers: .option, isRepeat: false), at: 0.7)
        #expect(duplicate == HotkeyDecision(consume: true))
        let up = hotkey.handle(.keyUp(code: Self.space), at: 1)
        #expect(up == HotkeyDecision(events: mode == .pushToTalk ? [.stopRequested] : [], consume: true))
    }

    @Test func keyTriggerNeedsExactModifiers() {
        var hotkey = interpreter(.pushToTalk, triggers: [Self.keyTrigger])
        #expect(hotkey.handle(.keyDown(code: Self.space, modifiers: [], isRepeat: false), at: 0) == .ignore)
        #expect(hotkey.handle(.keyUp(code: Self.space), at: 0.1) == .ignore)
        let extra = hotkey.handle(.keyDown(code: Self.space, modifiers: [.option, .shift], isRepeat: false), at: 1)
        #expect(extra == .ignore)
        #expect(hotkey.handle(.keyDown(code: Self.space, modifiers: [], isRepeat: true), at: 1.1) == .ignore)
    }

    @Test func secondTriggerWhileOneIsHeldIsIgnored() {
        var hotkey = interpreter(.pushToTalk, triggers: [.modifiers(.option), Self.keyTrigger])
        _ = hotkey.handle(.modifiersChanged(.option), at: 0)
        let key = hotkey.handle(.keyDown(code: Self.space, modifiers: .option, isRepeat: false), at: 0.5)
        #expect(key == HotkeyDecision(consume: true))
        #expect(hotkey.handle(.keyUp(code: Self.space), at: 0.6) == HotkeyDecision(consume: true))
        #expect(hotkey.handle(.modifiersChanged([]), at: 1).events == [.stopRequested])

        // And the other way round: modifier changes do not disturb a held key trigger.
        _ = hotkey.handle(.keyDown(code: Self.space, modifiers: .option, isRepeat: false), at: 2)
        hotkey.sessionStateChanged(.idle)
        #expect(hotkey.handle(.modifiersChanged([]), at: 2.1) == .ignore)
    }

    // MARK: Escape

    @Test func escapeCancelsWhileRecordingAndIsConsumed() {
        var hotkey = interpreter(.pushToTalk)
        _ = hotkey.handle(.modifiersChanged(.function), at: 0)
        let down = hotkey.handle(.keyDown(code: Self.escape, modifiers: .function, isRepeat: false), at: 1)
        #expect(down == HotkeyDecision(events: [.cancelRequested], consume: true))
        let held = hotkey.handle(.keyDown(code: Self.escape, modifiers: .function, isRepeat: true), at: 1.5)
        #expect(held == HotkeyDecision(consume: true))
        #expect(hotkey.handle(.keyUp(code: Self.escape), at: 2) == HotkeyDecision(consume: true))
        // Releasing the trigger after a cancel does nothing.
        #expect(hotkey.handle(.modifiersChanged([]), at: 3) == .ignore)
        #expect(hotkey.predictedState == .idle)
    }

    @Test(arguments: [DictationState.idle, .processing, .inserting, .failed(reason: "x")])
    func escapePassesThroughWhenNotRecording(state: DictationState) {
        var hotkey = interpreter(.toggle, state: state)
        #expect(hotkey.handle(.keyDown(code: Self.escape, modifiers: [], isRepeat: false), at: 0) == .ignore)
        #expect(hotkey.handle(.keyUp(code: Self.escape), at: 0.1) == .ignore)
    }

    // MARK: Session state

    @Test(arguments: [DictationState.processing, .inserting])
    func pressWhileBusyDoesNothing(state: DictationState) {
        var hotkey = interpreter(.pushToTalk, state: state)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 0) == .ignore)
        hotkey.sessionStateChanged(.recording)
        #expect(hotkey.handle(.modifiersChanged([]), at: 1) == .ignore)
    }

    @Test func pressAfterFailureResetsAndStarts() {
        var hotkey = interpreter(.pushToTalk)
        hotkey.sessionStateChanged(.failed(reason: "x"))
        #expect(hotkey.handle(.modifiersChanged(.function), at: 0).events == [.reset, .startRequested])
        #expect(hotkey.handle(.modifiersChanged([]), at: 1).events == [.stopRequested])
    }

    @Test func sessionStateCorrectsThePrediction() {
        var hotkey = interpreter(.pushToTalk)
        _ = hotkey.handle(.modifiersChanged(.function), at: 0)
        hotkey.sessionStateChanged(.failed(reason: "no microphone"))
        #expect(hotkey.handle(.modifiersChanged([]), at: 1) == .ignore)
    }

    // MARK: Interrupted input

    @Test func interruptionFinishesAHeldPushToTalkRecording() {
        var hotkey = interpreter(.pushToTalk)
        _ = hotkey.handle(.modifiersChanged(.function), at: 0)
        #expect(hotkey.inputInterrupted(at: 1) == [.stopRequested])
        // The lost release is not needed, and the next press works.
        hotkey.sessionStateChanged(.idle)
        #expect(hotkey.handle(.modifiersChanged([]), at: 2) == .ignore)
        #expect(hotkey.handle(.modifiersChanged(.function), at: 3).events == [.startRequested])
    }

    @Test func interruptionWithNothingHeldDoesNothing() {
        var hotkey = interpreter(.toggle, triggers: [Self.keyTrigger])
        #expect(hotkey.inputInterrupted(at: 0).isEmpty)
        _ = hotkey.handle(.keyDown(code: Self.space, modifiers: .option, isRepeat: false), at: 1)
        #expect(hotkey.inputInterrupted(at: 1.5).isEmpty)
        #expect(hotkey.predictedState == .recording)
        // Consumed keys were forgotten, so the stray key-up passes through.
        #expect(hotkey.handle(.keyUp(code: Self.space), at: 2) == .ignore)
    }

    @Test func defaultsCoverFnAndAStandardModifierFallback() {
        let configuration = HotkeyConfiguration()
        #expect(configuration.triggers == [.modifiers(.function), .modifiers([.control, .option])])
        #expect(configuration.mode == .pushToTalk)
        #expect(configuration.cancelKeyCode == 53)
        #expect(HotkeyInterpreter().predictedState == .idle)
    }

    // MARK: Paste last

    private static let pasteKey: UInt16 = 9
    private static let pasteModifiers: HotkeyModifiers = [.control, .command]

    @Test func thePasteLastShortcutIsConsumedAndReportedOnce() {
        var hotkey = interpreter(.pushToTalk)
        #expect(HotkeyConfiguration().pasteLast == .key(code: Self.pasteKey, modifiers: Self.pasteModifiers))
        let down = hotkey.handle(.keyDown(code: Self.pasteKey, modifiers: Self.pasteModifiers, isRepeat: false), at: 0)
        #expect(down == HotkeyDecision(consume: true, pasteLast: true))
        // Holding the key repeats; the repeats and the release are swallowed without pasting again.
        let again = hotkey.handle(
            .keyDown(code: Self.pasteKey, modifiers: Self.pasteModifiers, isRepeat: true), at: 0.5)
        #expect(again == HotkeyDecision(consume: true))
        #expect(hotkey.handle(.keyUp(code: Self.pasteKey), at: 1) == HotkeyDecision(consume: true))
        #expect(hotkey.predictedState == .idle)
    }

    @Test func plainPasteAndOtherModifiersPassThrough() {
        var hotkey = interpreter(.pushToTalk)
        #expect(hotkey.handle(.keyDown(code: Self.pasteKey, modifiers: .command, isRepeat: false), at: 0) == .ignore)
        let extra: HotkeyModifiers = [.control, .command, .shift]
        #expect(hotkey.handle(.keyDown(code: Self.pasteKey, modifiers: extra, isRepeat: false), at: 1) == .ignore)
    }

    @Test(arguments: [DictationState.recording, .processing, .inserting])
    func pasteLastIsSwallowedDuringADictation(state: DictationState) {
        var hotkey = interpreter(.toggle, state: state)
        let down = hotkey.handle(.keyDown(code: Self.pasteKey, modifiers: Self.pasteModifiers, isRepeat: false), at: 0)
        #expect(down == HotkeyDecision(consume: true))
        #expect(hotkey.predictedState == state)
    }

    @Test func pasteLastWorksAfterAFailedSessionAndCanBeTurnedOff() {
        var failed = interpreter(.pushToTalk, state: .failed(reason: "x"))
        let down = failed.handle(.keyDown(code: Self.pasteKey, modifiers: Self.pasteModifiers, isRepeat: false), at: 0)
        #expect(down.pasteLast)

        var off = HotkeyInterpreter(configuration: HotkeyConfiguration(pasteLast: nil))
        let ignored = off.handle(.keyDown(code: Self.pasteKey, modifiers: Self.pasteModifiers, isRepeat: false), at: 0)
        #expect(ignored == .ignore)
    }
}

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

    @Test func accidentalTapCancels() {
        var hotkey = interpreter(.pushToTalk)
        _ = hotkey.handle(.modifiersChanged(.function), at: 0)
        #expect(hotkey.handle(.modifiersChanged([]), at: 0.1).events == [.cancelRequested])
        #expect(hotkey.predictedState == .idle)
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

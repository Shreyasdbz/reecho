// ShortcutRecorderTests.swift
// Modifier-only and key chord capture, validation, and live interpreter behavior.

import Testing

@testable import ReechoCore

@Suite struct ShortcutRecorderTests {
    @Test func recordsRightSideAndReleasesBeforeReturningAModifierShortcut() {
        var recorder = ShortcutRecorder()
        #expect(recorder.handle(.modifiersChanged([.option, .rightOption])) == nil)
        #expect(recorder.handle(.modifiersChanged([])) == .captured(.modifiers([.option, .rightOption])))
        #expect(recorder.handle(.modifiersChanged([])) == nil)
        #expect(HotkeyTrigger.modifiers([.option, .rightOption]).displayName == "Right Option")
        #expect(HotkeyTrigger.modifiers([.command, .rightCommand]).displayName == "Right Command")
    }

    @Test func releasingRightOptionDoesNotReplaceItWithLeftOption() {
        var recorder = ShortcutRecorder()
        _ = recorder.handle(.modifiersChanged(.option))
        _ = recorder.handle(.modifiersChanged([.option, .rightOption]))
        _ = recorder.handle(.modifiersChanged(.option))
        #expect(recorder.handle(.modifiersChanged([])) == .captured(.modifiers([.option, .rightOption])))
    }

    @Test func recordsTheLargestModifierCombination() {
        var recorder = ShortcutRecorder()
        #expect(recorder.handle(.modifiersChanged([.option, .rightOption])) == nil)
        #expect(recorder.handle(.modifiersChanged([.option, .rightOption, .control])) == nil)
        #expect(recorder.handle(.modifiersChanged(.control)) == nil)
        #expect(recorder.handle(.modifiersChanged([])) == .captured(.modifiers([.control, .option])))
        #expect(recorder.handle(.modifiersChanged(.function)) == nil)
        #expect(recorder.handle(.modifiersChanged([])) == .captured(.modifiers(.function)))
    }

    @Test func capturesOneKeyChordAndDoesNotReplaceItOnRelease() {
        var recorder = ShortcutRecorder()
        _ = recorder.handle(.modifiersChanged([.control, .option, .rightOption]))
        let expected = HotkeyTrigger.key(code: 0, modifiers: [.control, .option])
        #expect(
            recorder.handle(.keyDown(code: 0, modifiers: [.control, .option, .rightOption], isRepeat: false))
                == .captured(expected))
        #expect(recorder.handle(.keyDown(code: 0, modifiers: [.control, .option], isRepeat: true)) == nil)
        #expect(recorder.handle(.keyUp(code: 0)) == nil)
        #expect(recorder.handle(.modifiersChanged([])) == nil)
        #expect(recorder.handle(.keyDown(code: 53, modifiers: [], isRepeat: false)) == .cancelled)
    }

    @Test func rejectsConflictsAndInvalidBindingsWithoutChangingCurrentKeys() {
        var settings = ReechoSettings()
        let initial = settings
        let sameChord = HotkeyConfiguration.defaultPasteLast
        #expect(settings.setShortcut(sameChord, for: .dictation) != nil)
        #expect(settings.setShortcut(.modifiers([.command, .rightCommand]), for: .dictation) != nil)
        #expect(settings.setShortcut(.key(code: 1, modifiers: [.control, .option, .shift]), for: .pasteLast) != nil)
        #expect(settings.setShortcut(.modifiers(.function), for: .pasteLast) != nil)
        #expect(settings.setShortcut(.modifiers([]), for: .dictation) != nil)
        #expect(settings.setShortcut(.modifiers([.command, .rightOption]), for: .dictation) != nil)
        #expect(settings.setShortcut(.key(code: 0, modifiers: []), for: .dictation) != nil)
        #expect(settings.setShortcut(.key(code: 53, modifiers: .control), for: .dictation) != nil)
        #expect(settings.setShortcut(.key(code: 9, modifiers: .command), for: .pasteLast) != nil)
        #expect(settings.setShortcut(.key(code: 49, modifiers: [.shift, .command]), for: .dictation) != nil)
        #expect(settings == initial)
        settings.disablePasteLastShortcut()
        #expect(settings.setShortcut(.modifiers([.command, .rightCommand]), for: .dictation) == nil)
        #expect(settings.setShortcut(.key(code: 0, modifiers: [.control, .option]), for: .pasteLast) == nil)
    }

    @Test func rightOptionDrivesDoublePressAndLeftOptionDoesNot() {
        var settings = ReechoSettings()
        let right: HotkeyModifiers = [.option, .rightOption]
        settings.setShortcut(.modifiers(right), for: .dictation)
        var interpreter = HotkeyInterpreter(configuration: settings.hotkeyConfiguration)
        #expect(interpreter.handle(.modifiersChanged(.option), at: 1).events.isEmpty)
        #expect(interpreter.handle(.modifiersChanged(right), at: 1.1).events == [.startRequested])
        // Right went up with the left still down.
        #expect(interpreter.handle(.modifiersChanged(.option), at: 1.18).events.isEmpty)
        #expect(interpreter.handle(.modifiersChanged(right), at: 1.3).locks)
        #expect(interpreter.handle(.modifiersChanged([]), at: 1.4).events.isEmpty)
        #expect(interpreter.handle(.modifiersChanged(right), at: 2).events == [.stopRequested])
    }

    @Test func customChordsReachTheLiveInterpreterAfterReplacingTheDefaults() {
        var settings = ReechoSettings()
        let chord = HotkeyTrigger.key(code: 0, modifiers: [.command, .shift])
        let paste = HotkeyTrigger.key(code: 1, modifiers: [.control, .option])
        settings.setShortcut(chord, for: .dictation)
        settings.setShortcut(paste, for: .pasteLast)
        var interpreter = HotkeyInterpreter()
        interpreter.configuration = settings.hotkeyConfiguration
        #expect(interpreter.handle(.modifiersChanged(.function), at: 1) == .ignore)
        #expect(
            interpreter.handle(.keyDown(code: 1, modifiers: [.control, .option, .rightOption], isRepeat: false), at: 2)
                .pasteLast)
        #expect(
            interpreter.handle(.keyDown(code: 0, modifiers: [.command, .rightCommand, .shift], isRepeat: false), at: 3)
                .events == [.startRequested])
        #expect(interpreter.handle(.keyUp(code: 0), at: 4).events == [.stopRequested])
    }
}

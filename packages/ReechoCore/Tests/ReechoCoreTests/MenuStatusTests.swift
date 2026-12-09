// MenuStatusTests.swift
// The menu's status line and symbol, hotkey names, the stored hotkey mode and
// the acknowledgements.

import Testing

@testable import ReechoCore

@Suite struct MenuStatusTests {
    private let hotkey = HotkeyConfiguration()

    @Test func offersStudioActionsOnlyWhenAppropriate() {
        #expect(MenuStatus.studioControls(recording: false, busy: false, canStart: true) == .start(enabled: true))
        #expect(MenuStatus.studioControls(recording: false, busy: false, canStart: false) == .start(enabled: false))
        #expect(MenuStatus.studioControls(recording: true, busy: true, canStart: false) == .stop)
        #expect(MenuStatus.studioControls(recording: false, busy: true, canStart: true) == .busy)
    }

    @Test func offersPermissionRecoveryOnlyWhenDictationIsRestingAndAccessIsMissing() {
        #expect(MenuStatus.permissionRecovery(state: .idle, health: [.microphoneDenied]) == .openMicrophoneSettings)
        #expect(MenuStatus.permissionRecovery(state: .idle, health: [.microphoneNotDecided]) == .requestMicrophone)
        #expect(
            MenuStatus.permissionRecovery(state: .failed(reason: "accessibility"), health: [.accessibilityMissing])
                == .openAccessibilitySettings)
        #expect(MenuStatus.permissionRecovery(state: .idle, health: []) == nil)
        #expect(MenuStatus.permissionRecovery(state: .idle, health: [.microphoneMissing]) == nil)
        #expect(MenuStatus.permissionRecovery(state: .recording, health: [.microphoneDenied]) == nil)
    }

    @Test func namesTheHotkeys() {
        #expect(hotkey.triggerNames == "fn or ⌃⌥")
        #expect(HotkeyConfiguration.defaultPasteLast.displayName == "⌃⌘V")
        #expect(HotkeyTrigger.key(code: 200, modifiers: [.shift]).displayName == "⇧key 200")
    }

    @Test func namesRecordedKeysInTheActiveLayout() {
        let trigger = HotkeyTrigger.key(code: 0, modifiers: [.control, .option])
        let french: [UInt16: String] = [0: "Q"]
        let config = HotkeyConfiguration(triggers: [trigger])
        #expect(trigger.displayName(keyLabels: french) == "⌃⌥Q")
        #expect(config.triggerNames(keyLabels: french) == "⌃⌥Q")
        #expect(MenuStatus.line(state: .idle, health: [], hotkey: config, keyLabels: french) == "Hold ⌃⌥Q to dictate")
        #expect(HotkeyTrigger.modifiers(.function).displayName(keyLabels: french) == "fn")
        #expect(HotkeyTrigger.key(code: 123, modifiers: .option).displayName(keyLabels: french) == "⌥←")
    }

    @Test func storesTheHotkeyMode() {
        for mode in HotkeyMode.allCases {
            #expect(HotkeyMode(storedValue: mode.storedValue) == mode)
            #expect(!mode.title.isEmpty)
        }
        #expect(HotkeyMode(storedValue: nil) == .pushToTalk)
        #expect(HotkeyMode(storedValue: "junk") == .pushToTalk)
    }

    @Test func storesThePillVisibility() {
        for visibility in PillVisibility.allCases {
            #expect(PillVisibility(storedValue: visibility.storedValue) == visibility)
            #expect(!visibility.title.isEmpty)
        }
        #expect(PillVisibility(storedValue: nil) == .always)
        #expect(PillVisibility(storedValue: "junk") == .always)
    }

    @Test func describesWhatIsHappening() {
        func line(_ state: DictationState, _ health: [HealthIssue] = []) -> String {
            MenuStatus.line(state: state, health: health, hotkey: hotkey)
        }
        #expect(line(.idle) == "Hold fn or ⌃⌥ to dictate")
        #expect(
            MenuStatus.line(state: .idle, health: [], hotkey: HotkeyConfiguration(mode: .toggle))
                == "Press fn or ⌃⌥ to dictate")
        #expect(line(.recording) == "Listening…")
        #expect(
            MenuStatus.line(state: .recording, health: [], hotkey: hotkey, handsFree: true)
                == "Listening, Locked. Press fn or ⌃⌥ to finish.")
        #expect(line(.processing) == "Transcribing…")
        #expect(line(.inserting) == "Inserting…")
        #expect(line(.failed(reason: "Odd")) == "Dictation failed. Odd")
        #expect(
            line(.failed(reason: "microphone gone"), [.microphoneMissing])
                == "Dictation failed. No microphone found")
        #expect(
            line(.idle, [.historyNotSaved(reason: "full"), .accessibilityMissing]) == "Accessibility access needed")
        #expect(
            line(.idle, [.historyNotSaved(reason: "full"), .modelPreparing(.preparing(progress: nil))])
                == "Loading speech model…")
        #expect(line(.idle, [.historyNotSaved(reason: "full")]).hasPrefix("Hold"))
    }

    @Test func choosesTheSymbol() {
        #expect(MenuStatus.glyph(state: .idle, health: []) == .idle)
        #expect(MenuStatus.glyph(state: .idle, health: [.microphoneMissing]) == .attention)
        #expect(MenuStatus.glyph(state: .idle, health: [.historyNotSaved(reason: "full")]) == .idle)
        #expect(MenuStatus.glyph(state: .recording, health: []) == .recording)
        #expect(MenuStatus.glyph(state: .recording, health: [], handsFree: true) == .locked)
        // The lock belongs to a recording only.
        #expect(MenuStatus.glyph(state: .processing, health: [], handsFree: true) == .processing)
        #expect(MenuStatus.glyph(state: .processing, health: []) == .processing)
        #expect(MenuStatus.glyph(state: .inserting, health: []) == .processing)
        #expect(MenuStatus.glyph(state: .failed(reason: "x"), health: []) == .attention)
        #expect(Set(MenuGlyph.allCases.map(\.assetName)).count == MenuGlyph.allCases.count)
        #expect(MenuGlyph.allCases.allSatisfy { $0.accessibilityLabel.hasPrefix("Reecho") })
    }

    @Test func identifiesOnlyTheIssueAlreadyShownInTheStatus() {
        let loading = HealthIssue.modelPreparing(.preparing(progress: nil))
        let blockers: [HealthIssue] = [.microphoneMissing, .accessibilityMissing, loading]
        #expect(MenuStatus.headlineIssue(state: .idle, health: blockers) == .microphoneMissing)
        #expect(MenuStatus.headlineIssue(state: .idle, health: [loading]) == loading)
        #expect(MenuStatus.headlineIssue(state: .recording, health: blockers) == nil)
        #expect(
            MenuStatus.headlineIssue(state: .failed(reason: "microphone gone"), health: blockers) == .microphoneMissing)
        #expect(MenuStatus.headlineIssue(state: .failed(reason: "Other"), health: blockers) == nil)
    }

    @Test func recentPreviewCollapsesWhitespaceAndBoundsGraphemes() {
        #expect(MenuStatus.recentPreview("  A draft\n\tfor tomorrow. \r\n") == "A draft for tomorrow.")
        #expect(MenuStatus.recentPreview("\t\n ") == nil)
        let emoji = "👩🏽‍💻"
        #expect(MenuStatus.recentPreview(String(repeating: emoji, count: 40)) == String(repeating: emoji, count: 40))
        #expect(
            MenuStatus.recentPreview(String(repeating: emoji, count: 41)) == String(repeating: emoji, count: 39) + "…")
    }

    @Test func offersOneActionableMenuBlockerWithoutRoutineStatus() {
        let loading = HealthIssue.modelPreparing(.preparing(progress: nil))
        let blockers: [HealthIssue] = [.microphoneMissing, .accessibilityMissing, loading]
        #expect(MenuStatus.recoveryIssue(state: .idle, health: blockers) == .microphoneMissing)
        #expect(
            MenuStatus.recoveryIssue(state: .failed(reason: "Missing Accessibility"), health: blockers)
                == .accessibilityMissing)
        #expect(MenuStatus.recoveryIssue(state: .failed(reason: "Other"), health: blockers) == .microphoneMissing)
        #expect(MenuStatus.recoveryIssue(state: .idle, health: [loading, .historyNotSaved(reason: "full")]) == nil)
        #expect(MenuStatus.recoveryIssue(state: .recording, health: blockers) == nil)
    }

    @Test func creditsTheSpeechModel() {
        let model = Acknowledgement.all[0]
        #expect(model.licence == "CC BY 4.0")
        #expect(model.credit.contains("NVIDIA"))
        #expect(model.id == model.name)
        #expect(Acknowledgement.all.allSatisfy { $0.link.hasPrefix("https://") })
    }
}

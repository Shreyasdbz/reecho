// MenuStatusTests.swift
// The menu's status line and symbol, hotkey names, the stored hotkey mode and
// the acknowledgements.

import Testing

@testable import ReechoCore

@Suite struct MenuStatusTests {
    private let hotkey = HotkeyConfiguration()

    @Test func namesTheHotkeys() {
        #expect(hotkey.triggerNames == "fn or ⌃⌥")
        #expect(HotkeyConfiguration.defaultPasteLast.displayName == "⌃⌘V")
        #expect(HotkeyTrigger.key(code: 200, modifiers: [.shift]).displayName == "⇧key 200")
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
        #expect(line(.idle) == "Ready: hold fn or ⌃⌥ to dictate, double-press to lock")
        #expect(
            MenuStatus.line(state: .idle, health: [], hotkey: HotkeyConfiguration(doublePressLocks: false))
                == "Ready: hold fn or ⌃⌥ to dictate")
        #expect(
            MenuStatus.line(state: .idle, health: [], hotkey: HotkeyConfiguration(mode: .toggle))
                == "Ready: press fn or ⌃⌥ to dictate")
        #expect(line(.recording) == "Listening… Esc cancels")
        #expect(
            MenuStatus.line(state: .recording, health: [], hotkey: hotkey, handsFree: true)
                == "Listening, locked… press fn or ⌃⌥ to finish, Esc cancels")
        #expect(line(.processing) == "Transcribing…")
        #expect(line(.inserting) == "Inserting…")
        #expect(line(.failed(reason: "Odd")) == "Last dictation failed: Odd")
        #expect(
            line(.failed(reason: "microphone gone"), [.microphoneMissing])
                == "Last dictation failed: No microphone found")
        #expect(
            line(.idle, [.historyNotSaved(reason: "full"), .accessibilityMissing]) == "Accessibility access needed")
        #expect(
            line(.idle, [.historyNotSaved(reason: "full"), .modelPreparing(.preparing(progress: nil))])
                == "Loading speech model…")
        #expect(line(.idle, [.historyNotSaved(reason: "full")]).hasPrefix("Ready"))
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

    @Test func creditsTheSpeechModel() {
        let model = Acknowledgement.all[0]
        #expect(model.licence == "CC BY 4.0")
        #expect(model.credit.contains("NVIDIA"))
        #expect(model.id == model.name)
        #expect(Acknowledgement.all.allSatisfy { $0.link.hasPrefix("https://") })
    }
}

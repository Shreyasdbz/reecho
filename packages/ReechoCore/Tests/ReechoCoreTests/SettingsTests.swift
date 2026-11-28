// SettingsTests.swift
// Every setting survives a write and a read, defaults apply to a fresh or
// damaged store, the keys that predate the codec are unchanged, and the
// haptic plan and the main window's pages are what the app shows.

import Testing

@testable import ReechoCore

@Suite struct SettingsTests {
    @Test func aFreshStoreGivesTheDefaults() {
        let settings = ReechoSettings(storage: InMemorySettingsStorage())
        #expect(settings == ReechoSettings())
        #expect(settings.hotkeyConfiguration == HotkeyConfiguration())
        #expect(settings.soundsEnabled && settings.hapticsEnabled && settings.soundVolume == SoundVolume.standard)
        #expect(settings.appearance == .system && settings.historyRetention == .days(30))
        #expect(settings.dictationLanguage == nil && settings.onboarding == OnboardingProgress())
    }

    @Test func everySettingRoundTrips() {
        var settings = ReechoSettings()
        settings.hotkeyMode = .toggle
        settings.doublePressLocks = false
        settings.pillVisibility = .whileDictating
        settings.dictationKey = .controlOption
        settings.pasteLastKey = .off
        settings.soundsEnabled = false
        settings.soundVolume = 0.25
        settings.hapticsEnabled = false
        settings.appearance = .dark
        settings.onboarding = OnboardingProgress(completed: true, step: .tryIt)
        settings.historyRetention = .forever
        settings.dictationLanguage = "de"
        var storage = InMemorySettingsStorage()
        settings.write(to: &storage)
        #expect(ReechoSettings(storage: storage) == settings)
        // Clearing the language goes back to following the system.
        settings.dictationLanguage = nil
        settings.write(to: &storage)
        #expect(ReechoSettings(storage: storage).dictationLanguage == nil)
        for key in DictationKey.allCases {
            for paste in PasteLastKey.allCases {
                settings.dictationKey = key
                settings.pasteLastKey = paste
                settings.write(to: &storage)
                #expect(ReechoSettings(storage: storage) == settings)
            }
        }
    }

    @Test func unreadableValuesFallBackToDefaults() {
        var storage = InMemorySettingsStorage()
        for key in ["hotkeyMode", "dictationKey", "pasteLastKey", "appearance", "onboarding", "historyRetention"] {
            storage.set("junk", forKey: key)
        }
        storage.set("loud", forKey: "soundVolume")
        #expect(ReechoSettings(storage: storage) == ReechoSettings())
        storage.set("7", forKey: "soundVolume")
        #expect(ReechoSettings(storage: storage).soundVolume == 1)
        storage.set("-1", forKey: "soundVolume")
        #expect(ReechoSettings(storage: storage).soundVolume == 0)
        #expect(SoundVolume.clamped(.nan) == SoundVolume.standard && SoundVolume.clamped(nil) == SoundVolume.standard)
    }

    @Test func keepsTheKeysOfEarlierVersions() {
        var storage = InMemorySettingsStorage()
        storage.set("toggle", forKey: "hotkeyMode")
        storage.set(false, forKey: "soundsEnabled")
        storage.set("done:tryIt", forKey: "onboarding")
        storage.set("7", forKey: "historyRetention")
        storage.set("fr", forKey: "dictationLanguage")
        let settings = ReechoSettings(storage: storage)
        #expect(settings.hotkeyMode == .toggle && !settings.soundsEnabled && settings.onboarding.completed)
        #expect(settings.historyRetention == .days(7) && settings.dictationLanguage == "fr")
    }

    @Test func describesTheKeyChoices() {
        #expect(DictationKey.functionOrControlOption.title == "fn or ⌃⌥")
        #expect(DictationKey.function.title == "fn" && DictationKey.controlOption.title == "⌃⌥")
        #expect(DictationKey.optionCommand.title == "⌥⌘")
        #expect(DictationKey.allCases.allSatisfy { !$0.detail.isEmpty && !$0.triggers.isEmpty })
        #expect(PasteLastKey.allCases.map(\.title) == ["⌃⌘V", "⌥⌘V", "⌃⌥V", "Off"])
        #expect(PasteLastKey.controlCommandV.trigger == HotkeyConfiguration.defaultPasteLast)
        // A paste shortcut never has the modifiers of a dictation key alone plus nothing: it always carries V.
        #expect(PasteLastKey.allCases.compactMap(\.trigger).allSatisfy { if case .key = $0 { true } else { false } })
        #expect(AppearanceChoice.allCases.map(\.title) == ["Match System", "Light", "Dark"])
        var settings = ReechoSettings()
        settings.dictationKey = .function
        settings.hotkeyMode = .toggle
        settings.pasteLastKey = .off
        #expect(
            settings.hotkeyConfiguration
                == HotkeyConfiguration(triggers: [.modifiers(.function)], mode: .toggle, pasteLast: nil))
    }

    @Test func choosesTheHaptic() {
        func pattern(_ from: DictationState, _ to: DictationState, capturesAudio: Bool = true) -> HapticPattern? {
            HapticPlan.pattern(
                for: DictationTransition(from: from, event: .reset, to: to), capturesAudio: capturesAudio)
        }
        #expect(pattern(.idle, .recording) == .levelChange)
        #expect(pattern(.recording, .processing) == .levelChange)
        #expect(pattern(.inserting, .idle) == .alignment)
        #expect(pattern(.processing, .failed(reason: "x")) == .generic)
        #expect(pattern(.recording, .idle) == nil && pattern(.processing, .inserting) == nil)
        #expect(pattern(.idle, .recording, capturesAudio: false) == nil)
        #expect(pattern(.recording, .processing, capturesAudio: false) == nil)
        #expect(pattern(.inserting, .idle, capturesAudio: false) == .alignment)
        #expect(HapticPattern.allCases.count == 3)
    }

    @Test func listsTheMainWindowPages() {
        #expect(MainPage.groups.flatMap { $0 } == MainPage.allCases)
        #expect(
            MainPage.allCases.map(\.title) == [
                "Quick Guide", "General", "Keys", "Dictionary", "History", "Sounds & Feedback", "Models", "Privacy",
                "About",
            ])
        #expect(Set(MainPage.allCases.map(\.symbolName)).count == MainPage.allCases.count)
        #expect(MainPage.allCases.allSatisfy { !$0.title.isEmpty && $0.id == $0.rawValue })
        #expect(MainPage(name: "history") == .history && MainPage(name: "junk") == .general)
        #expect(MainPage(name: nil) == .general)
    }

    @Test func showsInTheDockOnlyWhileAWindowIsOpen() {
        #expect(!DockPresence.showsInDock(mainWindowOpen: false, onboardingOpen: false))
        #expect(DockPresence.showsInDock(mainWindowOpen: true, onboardingOpen: false))
        #expect(DockPresence.showsInDock(mainWindowOpen: false, onboardingOpen: true))
    }

    @Test func saysWhatIsStored() {
        let facts = PrivacyFact.stored + PrivacyFact.neverStored + PrivacyFact.network
        #expect(Set(facts.map(\.id)).count == facts.count)
        #expect(facts.allSatisfy { !$0.detail.isEmpty })
        #expect(PrivacyFact.network.contains { $0.detail.contains("huggingface.co") })
        #expect(PrivacyFact.network.contains { $0.title == "Software updates" && $0.detail.contains("optional") })
        #expect(PrivacyFact.neverStored.contains { $0.title == "Audio" })
        let links = [ProjectLinks.issues, ProjectLinks.newIssue, ProjectLinks.privacyPolicy, ProjectLinks.licence]
        #expect(links.allSatisfy { $0.hasPrefix(ProjectLinks.repository + "/") })
        #expect(ProjectLinks.repository.hasPrefix("https://github.com/") && !ProjectLinks.licenceName.isEmpty)
    }

    @Test func pasteLastNeverSharesItsModifiersWithTheDictationKey() {
        #expect(PasteLastKey.controlOptionV.conflicts(with: .functionOrControlOption))
        #expect(PasteLastKey.controlOptionV.conflicts(with: .controlOption))
        #expect(PasteLastKey.optionCommandV.conflicts(with: .optionCommand))
        #expect(!PasteLastKey.controlOptionV.conflicts(with: .function))
        #expect(!PasteLastKey.off.conflicts(with: .controlOption))
        #expect(PasteLastKey.choices(for: .controlOption) == [.controlCommandV, .optionCommandV, .off])
        for key in DictationKey.allCases {
            #expect(!PasteLastKey.controlCommandV.conflicts(with: key))
            for paste in PasteLastKey.allCases {
                var settings = ReechoSettings()
                settings.dictationKey = key
                settings.pasteLastKey = paste
                #expect(!settings.effectivePasteLastKey.conflicts(with: key))
                #expect(settings.hotkeyConfiguration.pasteLast == settings.effectivePasteLastKey.trigger)
                if !paste.conflicts(with: key) { #expect(settings.effectivePasteLastKey == paste) }
            }
        }
    }
}

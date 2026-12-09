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
        #expect(!settings.streamDictation)
        #expect(!settings.meetingOverlayEnabled)
        #expect(settings.automaticSummaries)
        #expect(
            settings.studioSpeechVoice == nil && settings.studioSpeechRate == .standard
                && !settings.studioSpeechSpeakers)
        #expect(!settings.overlayPositions.hasCustomPositions)
        #expect(settings.dictationLanguage == nil && settings.onboarding == OnboardingProgress())
    }

    @Test func everySettingRoundTrips() {
        var settings = ReechoSettings()
        settings.hotkeyMode = .toggle
        settings.doublePressLocks = false
        settings.pillVisibility = .whileDictating
        settings.meetingOverlayEnabled = true
        settings.automaticSummaries = false
        settings.studioSpeechVoice = "com.apple.voice.compact.en-US.Samantha"
        settings.studioSpeechRate = .slower
        settings.studioSpeechSpeakers = true
        settings.overlayPositions.setPosition(OverlayNormalizedPoint(x: 0.75, y: 0.25), for: "main-display")
        settings.streamDictation = true
        settings.setShortcut(.modifiers([.control, .option]), for: .dictation)
        settings.disablePasteLastShortcut()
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
    }

    @Test func unreadableValuesFallBackToDefaults() {
        var storage = InMemorySettingsStorage()
        for key in ["hotkeyMode", "dictationKey", "pasteLastKey", "appearance", "onboarding", "historyRetention"] {
            storage.set("junk", forKey: key)
        }
        storage.set("loud", forKey: "soundVolume")
        storage.set("unknown", forKey: "studioSpeechRate")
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

    @Test func readsEveryLegacyShortcut() {
        let legacyDictation: [(String, [HotkeyTrigger])] = [
            ("functionOrControlOption", HotkeyConfiguration.defaultTriggers),
            ("function", [.modifiers(.function)]),
            ("controlOption", [.modifiers([.control, .option])]),
            ("optionCommand", [.modifiers([.option, .command])]),
        ]
        let legacyPaste: [(String, HotkeyTrigger?)] = [
            ("controlCommandV", HotkeyConfiguration.defaultPasteLast),
            ("optionCommandV", .key(code: 9, modifiers: [.option, .command])),
            ("controlOptionV", .key(code: 9, modifiers: [.control, .option])),
            ("off", nil),
        ]
        var storage = InMemorySettingsStorage()
        for (value, triggers) in legacyDictation {
            storage.set(value, forKey: ReechoSettings.Key.dictationKey)
            #expect(ReechoSettings(storage: storage).hotkeyConfiguration.triggers == triggers)
        }
        storage.set("function", forKey: ReechoSettings.Key.dictationKey)
        for (value, trigger) in legacyPaste {
            storage.set(value, forKey: ReechoSettings.Key.pasteLastKey)
            #expect(ReechoSettings(storage: storage).pasteLastKey == trigger)
        }
        storage.set("controlOption", forKey: ReechoSettings.Key.dictationKey)
        storage.set("controlOptionV", forKey: ReechoSettings.Key.pasteLastKey)
        #expect(ReechoSettings(storage: storage).pasteLastKey == HotkeyConfiguration.defaultPasteLast)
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
                "Studio", "History", "Dictionary", "General", "Keys", "Models", "Dictation Pipeline", "Storage",
                "Sounds & Feedback",
                "Privacy", "Quick Guide", "About",
            ])
        #expect(MainPage.SidebarSection.library.pages == [.studio, .history, .dictionary])
        #expect(MainPage.SidebarSection.settings.pages.contains(.storage))
        #expect(MainPage.SidebarSection.help.pages == [.guide, .about])
        #expect(MainPage.allCases.allSatisfy { MainPage(name: $0.rawValue) == $0 })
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

    @Test func restoresTheLastDestinationAndDefaultsToStudio() {
        #expect(MainPage.restored(from: nil) == .studio)
        #expect(MainPage.restored(from: "removed") == .studio)
        for page in MainPage.allCases {
            #expect(MainPage.restored(from: page.rawValue) == page)
        }
    }

    @Test func searchesDestinationsByTitleAndSectionInSidebarOrder() {
        #expect(MainPage.destinations(matching: "   ") == MainPage.allCases)
        #expect(MainPage.destinations(matching: "libr") == [.studio, .history, .dictionary])
        #expect(MainPage.destinations(matching: "HÉLP quick") == [.guide])
        #expect(MainPage.destinations(matching: "sound storage").isEmpty)
    }

    @Test func snippetAliasesLeadToDictionary() {
        for query in ["snippets", "spoken snippets", "text expansion", "email signature"] {
            #expect(MainPage.destinations(matching: query) == [.dictionary])
        }
    }

    @Test func studioCaptureActionsAreSearchableByVerbAndKind() {
        #expect(StudioCaptureAction.matching("  ") == [.memo, .meeting, .screen])
        #expect(StudioCaptureAction.matching("STUDIO record") == [.memo, .meeting, .screen])
        #expect(StudioCaptureAction.matching("new screen") == [.screen])
        #expect(StudioCaptureAction.matching("record mémo") == [.memo])
        #expect(StudioCaptureAction.matching("meeting studio") == [.meeting])
        #expect(StudioCaptureAction.matching("start memo") == [.memo])
        #expect(StudioCaptureAction.matching("start meeting") == [.meeting])
        #expect(StudioCaptureAction.matching("record dictionary").isEmpty)
    }

    @Test func studioShortcutsYieldToConfiguredGlobalBindings() {
        let defaults = HotkeyConfiguration()
        let us: [UInt16: String] = [45: "N", 37: "L"]
        #expect(
            [StudioCaptureAction.memo, .meeting].allSatisfy {
                $0.shortcutAvailable(with: defaults, commandKeyLabels: us)
            })
        #expect(!StudioCaptureAction.screen.shortcutAvailable(with: defaults, commandKeyLabels: us))
        let memoPaste = HotkeyConfiguration(pasteLast: .key(code: 45, modifiers: [.command, .shift]))
        #expect(!StudioCaptureAction.memo.shortcutAvailable(with: memoPaste, commandKeyLabels: us))
        #expect(StudioCaptureAction.meeting.shortcutAvailable(with: memoPaste, commandKeyLabels: us))
        let optionCommand = HotkeyConfiguration(triggers: [.modifiers([.option, .command])])
        #expect(!StudioCaptureAction.meeting.shortcutAvailable(with: optionCommand, commandKeyLabels: us))
        let dvorak: [UInt16: String] = [45: "B", 37: "N"]
        #expect(StudioCaptureAction.memo.shortcutAvailable(with: memoPaste, commandKeyLabels: dvorak))
        let dvorakMemo = HotkeyConfiguration(pasteLast: .key(code: 37, modifiers: [.command, .shift]))
        #expect(!StudioCaptureAction.memo.shortcutAvailable(with: dvorakMemo, commandKeyLabels: dvorak))
        #expect(StudioCaptureAction.memo.shortcutAvailable(with: dvorakMemo, commandKeyLabels: us))
    }

    @Test func saysWhatIsStored() {
        let facts = PrivacyFact.stored + PrivacyFact.neverStored + PrivacyFact.network
        #expect(Set(facts.map(\.id)).count == facts.count)
        #expect(facts.allSatisfy { !$0.detail.isEmpty })
        #expect(PrivacyFact.network.contains { $0.detail.contains("huggingface.co") })
        #expect(PrivacyFact.network.contains { $0.title == "Software updates" && $0.detail.contains("optional") })
        #expect(PrivacyFact.neverStored.contains { $0.title == "Dictation audio" })
        #expect(PrivacyFact.stored.contains { $0.title == "Studio recordings" })
        #expect(PrivacyFact.network.contains { $0.title == "Library sync" })
        #expect(PrivacyFact.network.contains { $0.title == "Assistant access" })
        let links = [ProjectLinks.issues, ProjectLinks.newIssue, ProjectLinks.privacyPolicy, ProjectLinks.licence]
        #expect(links.allSatisfy { $0.hasPrefix(ProjectLinks.repository + "/") })
        #expect(ProjectLinks.repository.hasPrefix("https://github.com/") && !ProjectLinks.licenceName.isEmpty)
    }

    @Test func readAloudKeyEquivalentFollowsGlobalBindingsAndKeyboardLayout() {
        let us: [UInt16: String] = [15: "R", 7: "X"]
        let reordered: [UInt16: String] = [15: "X", 7: "R"]
        let chord = HotkeyTrigger.key(code: 15, modifiers: [.option, .command])
        var configuration = HotkeyConfiguration()
        func key(_ labels: [UInt16: String]) -> String {
            StudioReadAloudShortcut.keyEquivalent(with: configuration, commandKeyLabels: labels)
        }
        #expect(key(us) == "r")
        configuration.triggers = [chord]
        #expect(key(us).isEmpty)
        #expect(key([:]).isEmpty)
        #expect(key(reordered) == "r")
        configuration.triggers = [.modifiers([.option, .command])]
        #expect(key(us).isEmpty)
        configuration.triggers = HotkeyConfiguration.defaultTriggers
        configuration.pasteLast = chord
        #expect(key(us).isEmpty)
        configuration.pasteLast = .key(code: 15, modifiers: [.shift, .command])
        #expect(key(us) == "r")
    }

    @Test func restoresOnlyTheShortcuts() {
        var settings = ReechoSettings()
        settings.hotkeyMode = .toggle
        settings.doublePressLocks = false
        settings.disablePasteLastShortcut()
        let custom = HotkeyTrigger.modifiers([.option, .rightOption])
        #expect(settings.setShortcut(custom, for: .dictation) == nil)
        #expect(settings.setShortcut(.key(code: 1, modifiers: [.control, .command]), for: .pasteLast) == nil)
        var storage = InMemorySettingsStorage()
        settings.write(to: &storage)
        #expect(ReechoSettings(storage: storage) == settings)
        settings.restoreShortcutDefaults()
        #expect(settings.hotkeyConfiguration.triggers == HotkeyConfiguration.defaultTriggers)
        #expect(settings.pasteLastKey == HotkeyConfiguration.defaultPasteLast)
        #expect(settings.hotkeyMode == .toggle && !settings.doublePressLocks)
    }

    @Test func rejectsCorruptOrConflictingSavedBindings() {
        var storage = InMemorySettingsStorage()
        storage.set("modifiers:999", forKey: ReechoSettings.Key.dictationKey)
        storage.set("key:9:0", forKey: ReechoSettings.Key.pasteLastKey)
        #expect(ReechoSettings(storage: storage) == ReechoSettings())
        storage.set("modifiers:1", forKey: ReechoSettings.Key.dictationKey)
        #expect(ReechoSettings(storage: storage).pasteLastKey == nil)
    }
}

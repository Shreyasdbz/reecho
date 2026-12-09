// Settings.swift
// Every setting the app keeps, its default and its stored form. `ReechoSettings`
// reads and writes a `SettingsStorage`; the app gives it user defaults and the
// tests a dictionary, so persistence is tested without the app.

/// Where settings are kept. User defaults in the app.
public protocol SettingsStorage {
    func string(forKey key: String) -> String?
    func bool(forKey key: String) -> Bool?
    mutating func set(_ value: String?, forKey key: String)
    mutating func set(_ value: Bool, forKey key: String)
}

/// Settings kept in memory, for tests and previews.
public struct InMemorySettingsStorage: SettingsStorage, Sendable, Equatable {
    public var strings: [String: String] = [:]
    public var bools: [String: Bool] = [:]

    public init() {}

    public func string(forKey key: String) -> String? { strings[key] }
    public func bool(forKey key: String) -> Bool? { bools[key] }
    public mutating func set(_ value: String?, forKey key: String) { strings[key] = value }
    public mutating func set(_ value: Bool, forKey key: String) { bools[key] = value }
}

/// Light, dark, or whatever the system is.
public enum AppearanceChoice: String, Sendable, CaseIterable {
    case system, light, dark

    public var title: String {
        switch self {
        case .system: "Match System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    public init(storedValue: String?) {
        self = storedValue.flatMap(AppearanceChoice.init(rawValue:)) ?? .system
    }
}

/// All settings with their defaults.
public struct ReechoSettings: Sendable, Equatable {
    public var hotkeyMode = HotkeyMode.pushToTalk
    /// In push-to-talk, whether a double press locks the recording.
    public var doublePressLocks = true
    /// Whether the pill is always there or only around a dictation.
    public var pillVisibility = PillVisibility.always
    /// Whether the minimal right-edge live indicator is shown while recording in Studio.
    public var studioRecordingIndicatorEnabled = true
    /// Whether the floating overlay stays visible during Studio meetings and memos.
    public var meetingOverlayEnabled = false
    /// Whether Studio requests a summary for new transcripts when an installed model is available.
    public var automaticSummaries = true
    /// An installed system voice identifier, or `nil` for the default voice.
    public var studioSpeechVoice: String?
    /// The preferred read-aloud rate.
    public var studioSpeechRate = StudioSpeechRate.standard
    /// Whether Studio reads speaker labels before transcript passages.
    public var studioSpeechSpeakers = false
    /// Custom per-display positions for the floating overlay.
    public var overlayPositions = OverlayPositionStore()
    /// Custom per-display vertical positions for the right-edge live recording indicator.
    public var liveIndicatorPositions = EdgeIndicatorPositionStore()
    /// Whether supported editors insert a finished transcript in short bursts.
    public var streamDictation = false
    /// A custom binding, with the two default triggers used when no binding is set.
    public private(set) var dictationKey: HotkeyTrigger?
    /// A custom or default paste shortcut. Nil turns the action's shortcut off.
    public private(set) var pasteLastKey: HotkeyTrigger? = HotkeyConfiguration.defaultPasteLast
    public var soundsEnabled = true
    /// 0...1.
    public var soundVolume = SoundVolume.standard
    public var hapticsEnabled = true
    public var appearance = AppearanceChoice.system
    public var onboarding = OnboardingProgress()
    public var historyRetention = HistoryRetention.standard
    /// A language code, or `nil` to follow the system language.
    public var dictationLanguage: String?

    /// The keys in the storage. The first three and the last two predate this type; do not rename them.
    public enum Key {
        public static let hotkeyMode = "hotkeyMode"
        public static let soundsEnabled = "soundsEnabled"
        public static let onboarding = "onboarding"
        public static let doublePressLocks = "doublePressLocks"
        public static let pillVisibility = "pillVisibility"
        public static let studioRecordingIndicatorEnabled = "studioRecordingIndicatorEnabled"
        public static let meetingOverlayEnabled = "meetingOverlayEnabled"
        public static let automaticSummaries = "automaticSummaries"
        public static let studioSpeechVoice = "studioSpeechVoice"
        public static let studioSpeechRate = "studioSpeechRate"
        public static let studioSpeechSpeakers = "studioSpeechSpeakers"
        public static let overlayPositions = "overlayPositions"
        public static let liveIndicatorPositions = "liveIndicatorPositions"
        public static let streamDictation = "streamDictation"
        public static let dictationKey = "dictationKey"
        public static let pasteLastKey = "pasteLastKey"
        public static let soundVolume = "soundVolume"
        public static let hapticsEnabled = "hapticsEnabled"
        public static let appearance = "appearance"
        public static let historyRetention = "historyRetention"
        public static let dictationLanguage = "dictationLanguage"
    }

    public init() {}

    /// Reads every setting; a missing or unreadable value is its default.
    public init(storage: some SettingsStorage) {
        hotkeyMode = HotkeyMode(storedValue: storage.string(forKey: Key.hotkeyMode))
        doublePressLocks = storage.bool(forKey: Key.doublePressLocks) ?? true
        pillVisibility = PillVisibility(storedValue: storage.string(forKey: Key.pillVisibility))
        studioRecordingIndicatorEnabled = storage.bool(forKey: Key.studioRecordingIndicatorEnabled) ?? true
        meetingOverlayEnabled = storage.bool(forKey: Key.meetingOverlayEnabled) ?? false
        automaticSummaries = storage.bool(forKey: Key.automaticSummaries) ?? true
        studioSpeechVoice = storage.string(forKey: Key.studioSpeechVoice)
        studioSpeechRate = storage.string(forKey: Key.studioSpeechRate).flatMap(StudioSpeechRate.init) ?? .standard
        studioSpeechSpeakers = storage.bool(forKey: Key.studioSpeechSpeakers) ?? false
        overlayPositions = OverlayPositionStore(storedValue: storage.string(forKey: Key.overlayPositions))
        liveIndicatorPositions = EdgeIndicatorPositionStore(
            storedValue: storage.string(forKey: Key.liveIndicatorPositions))
        streamDictation = storage.bool(forKey: Key.streamDictation) ?? false
        dictationKey = Self.readDictationKey(storage.string(forKey: Key.dictationKey))
        pasteLastKey = Self.readPasteLastKey(storage.string(forKey: Key.pasteLastKey))
        if let pasteLastKey, dictationTriggers.contains(where: { $0.conflicts(withPasteLast: pasteLastKey) }) {
            let fallback = HotkeyConfiguration.defaultPasteLast
            self.pasteLastKey = dictationTriggers.contains { $0.conflicts(withPasteLast: fallback) } ? nil : fallback
        }
        soundsEnabled = storage.bool(forKey: Key.soundsEnabled) ?? true
        soundVolume = SoundVolume.clamped(storage.string(forKey: Key.soundVolume).flatMap(Double.init))
        hapticsEnabled = storage.bool(forKey: Key.hapticsEnabled) ?? true
        appearance = AppearanceChoice(storedValue: storage.string(forKey: Key.appearance))
        onboarding = OnboardingProgress(storedValue: storage.string(forKey: Key.onboarding))
        historyRetention =
            storage.string(forKey: Key.historyRetention).flatMap(HistoryRetention.init(storedValue:)) ?? .standard
        dictationLanguage = storage.string(forKey: Key.dictationLanguage)
    }

    /// Writes every setting.
    public func write(to storage: inout some SettingsStorage) {
        storage.set(hotkeyMode.storedValue, forKey: Key.hotkeyMode)
        storage.set(doublePressLocks, forKey: Key.doublePressLocks)
        storage.set(pillVisibility.storedValue, forKey: Key.pillVisibility)
        storage.set(studioRecordingIndicatorEnabled, forKey: Key.studioRecordingIndicatorEnabled)
        storage.set(meetingOverlayEnabled, forKey: Key.meetingOverlayEnabled)
        storage.set(automaticSummaries, forKey: Key.automaticSummaries)
        storage.set(studioSpeechVoice, forKey: Key.studioSpeechVoice)
        storage.set(studioSpeechRate.rawValue, forKey: Key.studioSpeechRate)
        storage.set(studioSpeechSpeakers, forKey: Key.studioSpeechSpeakers)
        storage.set(overlayPositions.storedValue, forKey: Key.overlayPositions)
        storage.set(liveIndicatorPositions.storedValue, forKey: Key.liveIndicatorPositions)
        storage.set(streamDictation, forKey: Key.streamDictation)
        storage.set(dictationKey?.storedValue, forKey: Key.dictationKey)
        storage.set(pasteLastKey?.storedValue ?? "off", forKey: Key.pasteLastKey)
        storage.set(soundsEnabled, forKey: Key.soundsEnabled)
        storage.set(String(SoundVolume.clamped(soundVolume)), forKey: Key.soundVolume)
        storage.set(hapticsEnabled, forKey: Key.hapticsEnabled)
        storage.set(appearance.rawValue, forKey: Key.appearance)
        storage.set(onboarding.storedValue, forKey: Key.onboarding)
        storage.set(historyRetention.storedValue, forKey: Key.historyRetention)
        storage.set(dictationLanguage, forKey: Key.dictationLanguage)
    }

    /// Restores the original triggers, keeping the mode and double-press setting.
    public mutating func restoreShortcutDefaults() {
        dictationKey = nil
        pasteLastKey = HotkeyConfiguration.defaultPasteLast
    }

    /// Disables the global shortcut. The menu action is still available.
    public mutating func disablePasteLastShortcut() { pasteLastKey = nil }

    /// Applies a shortcut or returns an explanation while keeping both previous shortcuts.
    @discardableResult
    public mutating func setShortcut(_ shortcut: HotkeyTrigger, for action: ShortcutAction) -> String? {
        if let message = shortcut.validationMessage(for: action) { return message }
        switch action {
        case .dictation:
            if let pasteLastKey, shortcut.conflicts(withPasteLast: pasteLastKey) {
                return "Choose a different shortcut or change Paste Last Transcript first."
            }
            dictationKey = shortcut
        case .pasteLast:
            if dictationTriggers.contains(where: { $0.conflicts(withPasteLast: shortcut) }) {
                return "This shortcut overlaps with the dictation key."
            }
            pasteLastKey = shortcut
        }
        return nil
    }

    private var dictationTriggers: [HotkeyTrigger] {
        dictationKey.map { [$0] } ?? HotkeyConfiguration.defaultTriggers
    }

    /// The hotkey configuration these settings describe.
    public var hotkeyConfiguration: HotkeyConfiguration {
        HotkeyConfiguration(
            triggers: dictationTriggers, mode: hotkeyMode, pasteLast: pasteLastKey,
            doublePressLocks: doublePressLocks)
    }

    private static func readDictationKey(_ stored: String?) -> HotkeyTrigger? {
        switch stored {
        case "function": return .modifiers(.function)
        case "controlOption": return .modifiers([.control, .option])
        case "optionCommand": return .modifiers([.option, .command])
        default: return readShortcut(stored, for: .dictation)
        }
    }

    private static func readPasteLastKey(_ stored: String?) -> HotkeyTrigger? {
        switch stored {
        case "off": return nil
        case "optionCommandV": return .key(code: 9, modifiers: [.option, .command])
        case "controlOptionV": return .key(code: 9, modifiers: [.control, .option])
        default: return readShortcut(stored, for: .pasteLast) ?? HotkeyConfiguration.defaultPasteLast
        }
    }

    private static func readShortcut(_ stored: String?, for action: ShortcutAction) -> HotkeyTrigger? {
        guard let stored, let shortcut = HotkeyTrigger(storedValue: stored),
            shortcut.validationMessage(for: action) == nil
        else { return nil }
        return shortcut
    }
}

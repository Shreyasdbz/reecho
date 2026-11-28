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

/// Which keys start a dictation.
public enum DictationKey: String, Sendable, CaseIterable {
    /// `fn`, and Control+Option for keyboards without `fn`.
    case functionOrControlOption
    case function
    case controlOption
    case optionCommand

    public var triggers: [HotkeyTrigger] {
        switch self {
        case .functionOrControlOption: [.modifiers(.function), .modifiers([.control, .option])]
        case .function: [.modifiers(.function)]
        case .controlOption: [.modifiers([.control, .option])]
        case .optionCommand: [.modifiers([.option, .command])]
        }
    }

    /// The name shown in settings: the keys, as written in the menu.
    public var title: String {
        triggers.map(\.displayName).joined(separator: " or ")
    }

    /// A line under the choice saying when to pick it.
    public var detail: String {
        switch self {
        case .functionOrControlOption: "fn on Apple keyboards, Control+Option on any other."
        case .function: "Apple keyboards only; other keyboards do not report fn."
        case .controlOption: "Works on every keyboard."
        case .optionCommand: "Works on every keyboard; avoid if an app you use needs ⌥⌘ held alone."
        }
    }

    public init(storedValue: String?) {
        self = storedValue.flatMap(DictationKey.init(rawValue:)) ?? .functionOrControlOption
    }
}

/// The shortcut that inserts the last transcript again.
public enum PasteLastKey: String, Sendable, CaseIterable {
    case controlCommandV
    case optionCommandV
    case controlOptionV
    case off

    /// Virtual key code of V.
    static let keyCode: UInt16 = 9

    public var trigger: HotkeyTrigger? {
        switch self {
        case .controlCommandV: .key(code: Self.keyCode, modifiers: [.control, .command])
        case .optionCommandV: .key(code: Self.keyCode, modifiers: [.option, .command])
        case .controlOptionV: .key(code: Self.keyCode, modifiers: [.control, .option])
        case .off: nil
        }
    }

    public var title: String { trigger?.displayName ?? "Off" }

    /// Whether holding this shortcut's modifiers alone is itself the dictation key. Dictation would then
    /// start before V arrives and the shortcut could never fire.
    public func conflicts(with dictationKey: DictationKey) -> Bool {
        guard case .key(_, let modifiers) = trigger else { return false }
        return dictationKey.triggers.contains(.modifiers(modifiers))
    }

    /// The shortcuts that can be offered next to a dictation key.
    public static func choices(for dictationKey: DictationKey) -> [PasteLastKey] {
        allCases.filter { !$0.conflicts(with: dictationKey) }
    }

    public init(storedValue: String?) {
        self = storedValue.flatMap(PasteLastKey.init(rawValue:)) ?? .controlCommandV
    }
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
    public var dictationKey = DictationKey.functionOrControlOption
    public var pasteLastKey = PasteLastKey.controlCommandV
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
        dictationKey = DictationKey(storedValue: storage.string(forKey: Key.dictationKey))
        pasteLastKey = PasteLastKey(storedValue: storage.string(forKey: Key.pasteLastKey))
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
        storage.set(dictationKey.rawValue, forKey: Key.dictationKey)
        storage.set(pasteLastKey.rawValue, forKey: Key.pasteLastKey)
        storage.set(soundsEnabled, forKey: Key.soundsEnabled)
        storage.set(String(SoundVolume.clamped(soundVolume)), forKey: Key.soundVolume)
        storage.set(hapticsEnabled, forKey: Key.hapticsEnabled)
        storage.set(appearance.rawValue, forKey: Key.appearance)
        storage.set(onboarding.storedValue, forKey: Key.onboarding)
        storage.set(historyRetention.storedValue, forKey: Key.historyRetention)
        storage.set(dictationLanguage, forKey: Key.dictationLanguage)
    }

    /// The paste-last shortcut in force: the chosen one, or the default when the chosen one cannot fire
    /// with the dictation key.
    public var effectivePasteLastKey: PasteLastKey {
        pasteLastKey.conflicts(with: dictationKey) ? .controlCommandV : pasteLastKey
    }

    /// The hotkey configuration these settings describe.
    public var hotkeyConfiguration: HotkeyConfiguration {
        HotkeyConfiguration(
            triggers: dictationKey.triggers, mode: hotkeyMode, pasteLast: effectivePasteLastKey.trigger,
            doublePressLocks: doublePressLocks)
    }
}

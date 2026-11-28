// HotkeyConfiguration.swift
// What the dictation hotkey is and how it behaves: the triggers, the mode
// (hold or tap), the double-press lock and the timing thresholds. Pure data; the system event tap
// that produces the key events lives in the app target.

/// Modifier keys the hotkey logic distinguishes. Left and right variants are not told apart.
public struct HotkeyModifiers: OptionSet, Sendable, Hashable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let command = HotkeyModifiers(rawValue: 1 << 0)
    public static let option = HotkeyModifiers(rawValue: 1 << 1)
    public static let control = HotkeyModifiers(rawValue: 1 << 2)
    public static let shift = HotkeyModifiers(rawValue: 1 << 3)
    /// The `fn`/Globe key. Only Apple keyboards report it.
    public static let function = HotkeyModifiers(rawValue: 1 << 4)
}

/// A key combination that starts and stops a dictation.
public enum HotkeyTrigger: Sendable, Equatable {
    /// Modifier keys held on their own, for example `fn` or Control+Option.
    case modifiers(HotkeyModifiers)
    /// A key (virtual key code) pressed together with exactly these modifiers.
    case key(code: UInt16, modifiers: HotkeyModifiers)
}

/// How the trigger maps to a dictation.
public enum HotkeyMode: Sendable, Equatable, CaseIterable {
    /// Hold to record, release to finish.
    case pushToTalk
    /// Tap to start, tap again to finish.
    case toggle
}

/// The hotkey settings.
public struct HotkeyConfiguration: Sendable, Equatable {
    /// Virtual key code of Escape.
    public static let escapeKeyCode: UInt16 = 53
    /// Control+Command+V: next to the system's paste, and not a dictation trigger with a key added.
    public static let defaultPasteLast = HotkeyTrigger.key(code: 9, modifiers: [.control, .command])

    /// Any of these starts and stops a dictation. Listing `fn` first and a
    /// standard-modifier trigger second covers keyboards without a `fn` key.
    public var triggers: [HotkeyTrigger]
    public var mode: HotkeyMode
    /// Cancels the dictation while recording.
    public var cancelKeyCode: UInt16
    /// Inserts the most recent transcript again; `nil` switches the shortcut off. A modifier-only
    /// trigger is not supported here: it could not be told apart from the start of a dictation.
    public var pasteLast: HotkeyTrigger?
    /// A press this soon (seconds) after the previous release is treated as key bounce and ignored.
    public var debounceInterval: Double
    /// In push-to-talk, a hold shorter than this (seconds) is an accidental tap and cancels instead of finishing.
    public var minimumHold: Double
    /// In push-to-talk, whether a double press locks the recording so it carries on with no key held.
    public var doublePressLocks: Bool
    /// The longest gap (seconds) between the release of a short tap and the second press of a double press.
    public var doublePressInterval: Double

    public init(
        triggers: [HotkeyTrigger] = [.modifiers(.function), .modifiers([.control, .option])],
        mode: HotkeyMode = .pushToTalk,
        cancelKeyCode: UInt16 = HotkeyConfiguration.escapeKeyCode,
        pasteLast: HotkeyTrigger? = HotkeyConfiguration.defaultPasteLast,
        debounceInterval: Double = 0.05,
        minimumHold: Double = 0.2,
        doublePressLocks: Bool = true,
        doublePressInterval: Double = 0.3
    ) {
        self.triggers = triggers
        self.mode = mode
        self.cancelKeyCode = cancelKeyCode
        self.pasteLast = pasteLast
        self.debounceInterval = debounceInterval
        self.minimumHold = minimumHold
        self.doublePressLocks = doublePressLocks
        self.doublePressInterval = doublePressInterval
    }
}

/// Whether the system lets the app observe global key events.
public enum HotkeyPermissionState: Sendable, Equatable {
    /// Key events can be observed and consumed (Accessibility granted).
    case granted
    /// Key events can be observed but not consumed (Input Monitoring only):
    /// the hotkey works, but Escape and key triggers also reach the focused app.
    case listenOnly
    /// Neither permission is granted; the hotkey cannot work.
    case missing
}

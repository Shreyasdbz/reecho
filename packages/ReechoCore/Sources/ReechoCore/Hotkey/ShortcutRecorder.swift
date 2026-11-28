// ShortcutRecorder.swift
// Turns a sequence of key events into a shortcut and validates it against the other binding.

/// The action whose shortcut is being edited.
public enum ShortcutAction: Identifiable, Sendable {
    case dictation
    case pasteLast

    public var id: Self { self }

    /// The setting's visible name.
    public var title: String {
        switch self {
        case .dictation: "Dictation key"
        case .pasteLast: "Paste last transcript"
        }
    }
}

/// Records a key combination on key-down or a modifier-only shortcut when all modifiers are released.
public struct ShortcutRecorder: Sendable {
    /// What the recorder learned from this event.
    public enum Result: Equatable, Sendable {
        case captured(HotkeyTrigger)
        case cancelled
    }

    private var peak: HotkeyModifiers = []
    private var usedKey = false

    public init() {}

    /// Feeds a keyboard event to this recording.
    public mutating func handle(_ input: HotkeyInput) -> Result? {
        switch input {
        case .keyDown(let code, let modifiers, let isRepeat):
            guard !isRepeat else { return nil }
            usedKey = !modifiers.standardModifiers.isEmpty
            if code == HotkeyConfiguration.escapeKeyCode && modifiers.standardModifiers.isEmpty { return .cancelled }
            return .captured(.key(code: code, modifiers: modifiers.standardModifiers))
        case .keyUp:
            return nil
        case .modifiersChanged(let modifiers):
            let standard = modifiers.standardModifiers
            if standard.isEmpty {
                defer {
                    peak = []
                    usedKey = false
                }
                return peak.isEmpty || usedKey ? nil : .captured(.modifiers(peak))
            }
            let count = standard.rawValue.nonzeroBitCount
            let candidate = count == 1 ? modifiers : standard
            // A release can drop a side flag without changing the modifier count.
            // Keep the more specific binding until the entire chord is released.
            if count > peak.standardModifiers.rawValue.nonzeroBitCount || candidate.isStrictSuperset(of: peak) {
                peak = candidate
            }
            return nil
        }
    }
}

extension HotkeyTrigger {
    var isModifierOnly: Bool {
        if case .modifiers = self { return true }
        return false
    }

    /// An explanation to show when this shortcut cannot be assigned.
    public func validationMessage(for action: ShortcutAction) -> String? {
        switch self {
        case .modifiers(let modifiers):
            if action == .pasteLast { return "Include a non-modifier key for Paste Last Transcript." }
            if !modifiers.isValidShortcutSet { return "Press a modifier key or a key combination." }
        case .key(let code, let modifiers):
            if code == HotkeyConfiguration.escapeKeyCode { return "Esc is reserved for cancelling dictation." }
            if Self.keyNames[code] == nil || modifiers != modifiers.standardModifiers
                || modifiers.intersection([.command, .option, .control]).isEmpty
            {
                return "Press a key with Command, Option, or Control."
            }
            // Standard editing, window, app switching, and system search shortcuts.
            let commandKeys: Set<UInt16> = [
                0, 1, 3, 4, 5, 6, 7, 8, 9, 12, 13, 15, 31, 34, 35, 36, 37, 45, 46, 43, 47, 48, 50, 51,
            ]
            if modifiers == .command && commandKeys.contains(code)
                || code == 49 && modifiers.contains(.command)
                || code == 48 && (modifiers.contains(.command) || modifiers.contains(.control))
                || code == 6 && modifiers == [.shift, .command]
            {
                return "Choose a shortcut that isn’t reserved by macOS."
            }
        }
        return nil
    }

    /// A paste chord conflicts if pressing its modifiers can start dictation before the key arrives.
    func conflicts(withPasteLast paste: HotkeyTrigger) -> Bool {
        guard case .key(_, let modifiers) = paste else { return false }
        switch self {
        case .modifiers(let required): return modifiers.isSuperset(of: required.standardModifiers)
        case .key: return self == paste
        }
    }

    /// Encodes the physical key code and modifier mask without depending on key labels.
    var storedValue: String {
        switch self {
        case .modifiers(let modifiers): "modifiers:\(modifiers.rawValue)"
        case .key(let code, let modifiers): "key:\(code):\(modifiers.rawValue)"
        }
    }

    init?(storedValue: String) {
        let parts = storedValue.split(separator: ":", omittingEmptySubsequences: false)
        guard let last = parts.last, let mask = UInt16(last) else { return nil }
        let modifiers = HotkeyModifiers(rawValue: mask)
        if parts.count == 2, parts[0] == "modifiers" {
            self = .modifiers(modifiers)
        } else if parts.count == 3, parts[0] == "key", let code = UInt16(parts[1]) {
            self = .key(code: code, modifiers: modifiers)
        } else {
            return nil
        }
    }
}

extension HotkeyModifiers {
    fileprivate var isValidShortcutSet: Bool {
        if isEmpty { return false }
        if self == standardModifiers { return true }
        return Self.sidedKeys.contains { self == [$0.base, $0.right] }
    }
}

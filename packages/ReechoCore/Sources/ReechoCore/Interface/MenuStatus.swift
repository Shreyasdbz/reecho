// MenuStatus.swift
// The words and the symbol of the menu bar item, the names of the hotkey
// for display, the stored form of the settings that have no other home, and
// the acknowledgements the app must show. Text only; the views are in the app.

extension HotkeyTrigger {
    /// How the trigger is written for the user: "fn", "⌃⌥", "⌃⌘V".
    public var displayName: String { displayName(keyLabels: [:]) }

    /// Names a physical shortcut with printable keycaps supplied by the active keyboard layout.
    public func displayName(keyLabels: [UInt16: String]) -> String {
        switch self {
        case .modifiers(let modifiers):
            HotkeyModifiers.sidedKeys.first { modifiers == [$0.base, $0.right] }?.name ?? modifiers.displayName
        case .key(let code, let modifiers):
            modifiers.displayName + (keyLabels[code] ?? Self.keyNames[code] ?? "key \(code)")
        }
    }

    /// Names of the supported physical key positions in the macOS ANSI layout.
    static let keyNames: [UInt16: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V", 11: "B",
        12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4",
        22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0", 30: "]", 31: "O",
        32: "U", 33: "[", 34: "I", 35: "P", 36: "Return", 37: "L", 38: "J", 39: "'", 40: "K",
        41: ";", 42: "\\", 43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 48: "Tab", 49: "Space",
        50: "`", 51: "Delete", 53: "Esc", 96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8",
        101: "F9", 103: "F11", 109: "F10", 111: "F12", 118: "F4", 120: "F2", 122: "F1",
        123: "←", 124: "→", 125: "↓", 126: "↑",
    ]
}

extension HotkeyModifiers {
    /// The modifier symbols in the order macOS writes them; `fn` alone is written "fn".
    public var displayName: String {
        var name = contains(.function) ? "fn" : ""
        for (modifier, symbol) in [(HotkeyModifiers.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        where contains(modifier) {
            name += symbol
        }
        return name
    }
}

extension HotkeyMode {
    /// The form kept in user defaults.
    public var storedValue: String {
        switch self {
        case .pushToTalk: "pushToTalk"
        case .toggle: "toggle"
        }
    }

    /// Reads `storedValue`; anything else is the default, push-to-talk.
    public init(storedValue: String?) {
        self = storedValue == HotkeyMode.toggle.storedValue ? .toggle : .pushToTalk
    }

    /// The name shown in settings.
    public var title: String {
        switch self {
        case .pushToTalk: "Hold to Talk"
        case .toggle: "Press to Start and Stop"
        }
    }
}

extension PillVisibility {
    /// The form kept in user defaults.
    public var storedValue: String {
        switch self {
        case .always: "always"
        case .whileDictating: "whileDictating"
        }
    }

    /// Reads `storedValue`; anything else is the default, always.
    public init(storedValue: String?) {
        self = storedValue == PillVisibility.whileDictating.storedValue ? .whileDictating : .always
    }

    /// The name shown in settings.
    public var title: String {
        switch self {
        case .always: "Always"
        case .whileDictating: "While Dictating"
        }
    }
}

extension HotkeyConfiguration {
    /// The dictation triggers for display: "fn or ⌃⌥".
    public var triggerNames: String { triggerNames(keyLabels: [:]) }

    /// Names the configured triggers using the same keycaps as the shortcut recorder.
    public func triggerNames(keyLabels: [UInt16: String]) -> String {
        triggers.map { $0.displayName(keyLabels: keyLabels) }.joined(separator: " or ")
    }
}

/// The menu bar item.
public enum MenuStatus {
    /// The Studio controls to show in the menu.
    public enum StudioControls: Equatable {
        case start(enabled: Bool)
        case stop
        case busy
    }

    /// A recording can be stopped even when another start is unavailable.
    public static func studioControls(recording: Bool, busy: Bool, canStart: Bool) -> StudioControls {
        if recording { return .stop }
        if busy { return .busy }
        return .start(enabled: canStart)
    }

    /// The first line of the menu: what Reecho is doing, or the most serious thing wrong.
    /// - Parameter handsFree: Whether the recording under way runs with no key held.
    public static func line(
        state: DictationState, health: [HealthIssue], hotkey: HotkeyConfiguration, handsFree: Bool = false,
        keyLabels: [UInt16: String] = [:]
    ) -> String {
        switch state {
        case .recording:
            return handsFree
                ? "Listening, Locked. Press \(hotkey.triggerNames(keyLabels: keyLabels)) to finish." : "Listening…"
        case .processing: return "Transcribing…"
        case .inserting: return "Inserting…"
        case .failed(let reason):
            return "Dictation failed. \(headlineIssue(state: state, health: health)?.title ?? reason)"
        case .idle: break
        }
        if let issue = headlineIssue(state: state, health: health) { return issue.title }
        guard hotkey.mode == .pushToTalk else { return "Press \(hotkey.triggerNames(keyLabels: keyLabels)) to dictate" }
        return "Hold \(hotkey.triggerNames(keyLabels: keyLabels)) to dictate"
    }

    /// The issue already described in the status line. Its recovery action should still be offered.
    public static func headlineIssue(state: DictationState, health: [HealthIssue]) -> HealthIssue? {
        switch state {
        case .failed(let reason): HealthReport.issue(explaining: reason, in: health)
        case .idle:
            health.first(where: \.isBlocking)
                ?? health.first {
                    if case .modelPreparing = $0 { true } else { false }
                }
        default: nil
        }
    }

    /// The one blocker the menu can help resolve, not routine progress or nonblocking notices.
    public static func recoveryIssue(state: DictationState, health: [HealthIssue]) -> HealthIssue? {
        guard state.isResting else { return nil }
        if let issue = headlineIssue(state: state, health: health), issue.isBlocking, issue.fix != nil {
            return issue
        }
        return health.first { $0.isBlocking && $0.fix != nil }
    }

    public static func permissionRecovery(state: DictationState, health: [HealthIssue]) -> HealthFix? {
        guard state.isResting else { return nil }
        return health.lazy.compactMap(\.fix).first { fix in
            switch fix {
            case .requestMicrophone, .openMicrophoneSettings, .requestAccessibility, .openAccessibilitySettings:
                true
            case .openSoundInputSettings, .retryModel:
                false
            }
        }
    }

    /// A short, single-line excerpt. The menu's actions still operate on the full transcript.
    public static func recentPreview(_ transcript: String) -> String? {
        let limit = 40
        var preview = ""
        var length = 0
        var needsSpace = false
        for character in transcript {
            if character.isWhitespace || character.isNewline {
                needsSpace = length > 0
                continue
            }
            if length + (needsSpace ? 1 : 0) >= limit {
                return String(preview.prefix(limit - 1)) + "…"
            }
            if needsSpace {
                preview.append(" ")
                length += 1
                needsSpace = false
            }
            preview.append(character)
            length += 1
        }
        return preview.isEmpty ? nil : preview
    }

    /// The glyph of the menu bar item.
    /// - Parameter handsFree: Whether the recording under way runs with no key held; it gets a lock.
    public static func glyph(state: DictationState, health: [HealthIssue], handsFree: Bool = false) -> MenuGlyph {
        switch state {
        case .recording: handsFree ? .locked : .recording
        case .processing, .inserting: .processing
        case .failed: .attention
        case .idle: health.contains(where: \.isBlocking) ? .attention : .idle
        }
    }
}

/// The menu bar glyphs. Each is a template image in the app's asset catalog, drawn by
/// `apps/mac/scripts/make-icon.swift`.
public enum MenuGlyph: String, Sendable, CaseIterable {
    case idle
    case recording
    case locked
    case processing
    case attention

    /// The name of the image in the asset catalog.
    public var assetName: String {
        switch self {
        case .idle: "MenuIdle"
        case .recording: "MenuRecording"
        case .locked: "MenuLocked"
        case .processing: "MenuProcessing"
        case .attention: "MenuAttention"
        }
    }

    /// What VoiceOver says for the menu bar item.
    public var accessibilityLabel: String {
        switch self {
        case .idle: "Reecho"
        case .recording: "Reecho, listening"
        case .locked: "Reecho, listening, locked"
        case .processing: "Reecho, transcribing"
        case .attention: "Reecho, needs attention"
        }
    }
}

/// Work by others that Reecho uses and must credit.
public struct Acknowledgement: Sendable, Equatable, Identifiable {
    public let name: String
    public let licence: String
    /// Who made it and what was changed, as the licence asks.
    public let credit: String
    public let link: String

    public var id: String { name }

    /// Everything the app ships or downloads. The speech model is CC BY 4.0, which requires this
    /// credit wherever the app lists licences (ADR 0004).
    public static let all: [Acknowledgement] = [
        Acknowledgement(
            name: "Parakeet TDT 0.6B v3 speech model",
            licence: "CC BY 4.0",
            credit: "Created by NVIDIA. Reecho downloads the Core ML conversion published by FluidInference "
                + "(parakeet-tdt-0.6b-v3-coreml) and uses it unmodified.",
            link: "https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3"),
        Acknowledgement(
            name: "Silero VAD", licence: "MIT",
            credit: "Voice activity detection by the Silero Team, converted to GGML for whisper.cpp.",
            link: "https://github.com/snakers4/silero-vad"),
        Acknowledgement(
            name: "Whisper", licence: "MIT",
            credit: "Speech model by OpenAI. Reecho downloads the GGML conversion published by Georgi Gerganov.",
            link: "https://huggingface.co/ggerganov/whisper.cpp"),
        Acknowledgement(
            name: "whisper.cpp", licence: "MIT",
            credit: "Local Whisper inference by the ggml community.",
            link: "https://github.com/ggml-org/whisper.cpp"),
        Acknowledgement(
            name: "llama.cpp", licence: "MIT",
            credit: "Local summary inference by the ggml community.",
            link: "https://github.com/ggml-org/llama.cpp"),
        Acknowledgement(
            name: "Qwen2.5-1.5B-Instruct", licence: "Apache-2.0",
            credit: "By Qwen. Reecho offers the official Q4_K_M GGUF model as an optional download.",
            link: "https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF"),
        Acknowledgement(
            name: "FluidAudio",
            licence: "Apache-2.0",
            credit: "By FluidInference. Runs the speech model on Core ML. Includes fastcluster (BSD 2-Clause) "
                + "and VBx (Apache-2.0).",
            link: "https://github.com/FluidInference/FluidAudio"),
        Acknowledgement(
            name: "Sparkle",
            licence: "MIT and bundled component licences",
            credit: "Checks for and installs verified macOS updates.",
            link: "https://sparkle-project.org/"),
        Acknowledgement(
            name: "SCOWL word lists",
            licence: "SCOWL licence (permissive)",
            credit: "Copyright 2000-2018 by Kevin Atkinson, with word lists by Alan Beale and others. Reecho "
                + "ships the English lists up to size 50, lower-cased and merged, to tell ordinary words from "
                + "misheard dictionary terms.",
            link: "https://github.com/en-wl/wordlist"),
    ]
}

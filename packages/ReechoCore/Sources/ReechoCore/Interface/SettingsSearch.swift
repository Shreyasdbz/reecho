// SettingsSearch.swift
// The local index of named settings and the words people might use to find them.

import Foundation

/// Searches setting names and aliases and returns their existing settings pages.
public enum SettingsSearch {
    /// The displayed setting name and the pane that contains it.
    public struct Result: Identifiable, Equatable, Sendable {
        public let title: String
        public let page: MainPage
        public var id: String { title }
    }

    /// Finds entries containing every query word; visible labels rank ahead of alias matches.
    public static func matches(_ query: String) -> [Result] {
        let terms = words(query)
        guard !terms.isEmpty else { return [] }
        return entries.enumerated().compactMap { index, entry -> (Result, Int, Int)? in
            let labels = words(entry.result.title)
            let allWords = labels + words(entry.result.page.title + " " + entry.aliases)
            guard terms.allSatisfy({ term in allWords.contains { $0.hasPrefix(term) } }) else { return nil }
            let labelMatches = terms.count { term in labels.contains { $0.hasPrefix(term) } }
            return (entry.result, labelMatches, index)
        }
        .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2 < $1.2 }
        .map(\.0)
    }

    private static func words(_ text: String) -> [Substring] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }
    }

    private static let entries: [(result: Result, aliases: String)] = [
        (Result(title: "Open at login", page: .general), "launch startup start boot"),
        (Result(title: "Recording indicator", page: .general), "pill waveform visibility hide show"),
        (Result(title: "Stream dictation text", page: .general), "live insertion typing interim partial"),
        (Result(title: "Formatting language", page: .general), "locale punctuation numbers"),
        (Result(title: "Test Microphone", page: .general), "mic audio input level"),
        (Result(title: "Software Updates", page: .general), "check schedule install automatically version"),
        (Result(title: ShortcutAction.dictation.title, page: .keys), "shortcut hotkey keyboard fn control option"),
        (Result(title: "Dictation mode", page: .keys), "push to talk toggle hold press"),
        (Result(title: "Double-press to lock", page: .keys), "hands free double tap"),
        (Result(title: ShortcutAction.pasteLast.title, page: .keys), "shortcut clipboard hotkey"),
        (Result(title: "Cancel dictation", page: .keys), "escape esc shortcut"),
        (Result(title: "Restore Defaults", page: .keys), "reset shortcuts hotkeys keybindings"),
        (Result(title: "Compare profiles", page: .models), "active switch balanced accurate dictation download model"),
        (Result(title: "Model details", page: .models), "size source revision finder files"),
        (Result(title: "Memo library", page: .storage), "studio location folder icloud drive files"),
        (Result(title: "Sync dictionary with this library", page: .storage), "shared words icloud"),
        (Result(title: "Play sounds", page: .sounds), "chime cue mute preview"),
        (Result(title: "Volume", page: .sounds), "loudness quiet sound"),
        (Result(title: "Haptic feedback", page: .sounds), "vibration trackpad force touch preview"),
        (Result(title: "Stored Data", page: .privacy), "local recordings transcripts retention"),
        (Result(title: "Network", page: .privacy), "offline internet connections"),
        (Result(title: "Manage History", page: .privacy), "delete transcripts retention"),
    ]
}

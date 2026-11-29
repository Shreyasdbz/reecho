// SettingsSearch.swift
// The local index of named settings and the words people might use to find them.

import Foundation

/// Searches setting names and aliases and returns their existing settings pages.
public enum SettingsSearch {
    /// Stable identifiers shared by the index and the corresponding form rows.
    public enum Anchor: Sendable {
        case openAtLogin, recordingIndicator, streamDictation, formattingLanguage, testMicrophone, softwareUpdates
        case dictationKey, dictationMode, doublePress, pasteLast, cancelDictation, restoreShortcuts
        case compareProfiles, modelDetails
        case memoLibrary, syncDictionary
        case playSounds, volume, hapticFeedback
        case storedData, network, manageHistory
    }

    /// The displayed setting name and the pane that contains it.
    public struct Result: Identifiable, Equatable, Sendable {
        public let id: Anchor
        public let title: String
        public let page: MainPage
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
        (Result(id: .openAtLogin, title: "Open at login", page: .general), "launch startup start boot"),
        (
            Result(id: .recordingIndicator, title: "Recording indicator", page: .general),
            "pill waveform visibility hide show"
        ),
        (
            Result(id: .streamDictation, title: "Stream dictation text", page: .general),
            "live insertion typing interim partial"
        ),
        (Result(id: .formattingLanguage, title: "Formatting language", page: .general), "locale punctuation numbers"),
        (Result(id: .testMicrophone, title: "Test Microphone", page: .general), "mic audio input level"),
        (
            Result(id: .softwareUpdates, title: "Software Updates", page: .general),
            "check schedule install automatically version"
        ),
        (
            Result(id: .dictationKey, title: ShortcutAction.dictation.title, page: .keys),
            "shortcut hotkey keyboard fn control option"
        ),
        (Result(id: .dictationMode, title: "Dictation mode", page: .keys), "push to talk toggle hold press"),
        (Result(id: .doublePress, title: "Double-press to lock", page: .keys), "hands free double tap"),
        (Result(id: .pasteLast, title: ShortcutAction.pasteLast.title, page: .keys), "shortcut clipboard hotkey"),
        (Result(id: .cancelDictation, title: "Cancel dictation", page: .keys), "escape esc shortcut"),
        (Result(id: .restoreShortcuts, title: "Restore Defaults", page: .keys), "reset shortcuts hotkeys keybindings"),
        (
            Result(id: .compareProfiles, title: "Compare profiles", page: .models),
            "active switch balanced accurate dictation download model"
        ),
        (Result(id: .modelDetails, title: "Model details", page: .models), "size source revision finder files"),
        (Result(id: .memoLibrary, title: "Memo library", page: .storage), "studio location folder icloud drive files"),
        (
            Result(id: .syncDictionary, title: "Sync dictionary with this library", page: .storage),
            "shared words icloud"
        ),
        (Result(id: .playSounds, title: "Play sounds", page: .sounds), "chime cue mute preview"),
        (Result(id: .volume, title: "Volume", page: .sounds), "loudness quiet sound"),
        (
            Result(id: .hapticFeedback, title: "Haptic feedback", page: .sounds),
            "vibration trackpad force touch preview"
        ),
        (Result(id: .storedData, title: "Stored Data", page: .privacy), "local recordings transcripts retention"),
        (Result(id: .network, title: "Network", page: .privacy), "offline internet connections"),
        (Result(id: .manageHistory, title: "Manage History", page: .privacy), "delete transcripts retention"),
    ]
}

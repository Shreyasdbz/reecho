// HistoryWiring.swift
// Opens the transcript history in Application Support and keeps the two
// settings that go with it (retention and dictation language) in user
// defaults. Wiring only; the store and its rules are in ReechoCore/Storage.

import AppKit
import Observation
import ReechoCore
import os

@MainActor
@Observable
final class HistoryWiring {
    let history: TranscriptHistory
    /// Why the history is not being written to disk, when the database could not be opened.
    let openError: String?

    /// How long transcripts are kept. Applied at once and remembered across launches.
    var retention: HistoryRetention {
        didSet {
            history.retention = retention
            UserDefaults.standard.set(retention.storedValue, forKey: Self.retentionKey)
        }
    }

    /// The language the formatter's language-dependent rules use; `nil` follows the system language.
    var languageOverride: String? {
        didSet { UserDefaults.standard.set(languageOverride, forKey: DictationLanguage.key) }
    }

    private static let retentionKey = "historyRetention"

    init() {
        let retention =
            UserDefaults.standard.string(forKey: Self.retentionKey).flatMap(HistoryRetention.init(storedValue:))
            ?? .standard
        self.retention = retention
        languageOverride = UserDefaults.standard.string(forKey: DictationLanguage.key)
        let log = Logger(subsystem: "app.reecho.mac", category: "history")
        do {
            let store = try SQLiteHistoryStore(url: try Self.databaseURL())
            history = TranscriptHistory(store: store, retention: retention)
            openError = nil
        } catch {
            // Dictation still works; transcripts are then kept for this run only, and the menu says so.
            log.error("history database unavailable: \(String(describing: error), privacy: .public)")
            history = TranscriptHistory(store: InMemoryHistoryStore(), retention: retention)
            openError = String(describing: error)
        }
    }

    /// `~/Library/Application Support/Reecho/History/history.sqlite`.
    static func databaseURL() throws -> URL {
        try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Reecho/History/history.sqlite")
    }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// The dictation language setting, readable from the transcription task.
enum DictationLanguage {
    static let key = "dictationLanguage"

    /// Languages offered in the menu: the ones the formatter has rules for, and Portuguese as the
    /// plain example of one it leaves alone. Any other language follows the system setting.
    static let choices: [(code: String, title: String)] = [
        ("en", "English"), ("de", "German"), ("fr", "French"), ("es", "Spanish"), ("pt", "Portuguese"),
    ]

    /// The chosen language, or the system's first preferred language.
    static var current: String? {
        UserDefaults.standard.string(forKey: key) ?? Locale.preferredLanguages.first
    }
}

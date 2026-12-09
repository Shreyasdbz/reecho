// DictionaryWiring.swift
// Opens the personal dictionary in Application Support and holds what the
// Dictionary page shows. Wiring only; the store, matching and file formats
// are in ReechoCore (ADR 0007).

import Foundation
import Observation
import ReechoCore
import os

@MainActor
@Observable
final class DictionaryWiring {
    /// The store the pipeline reads for every dictation.
    @ObservationIgnored let store: DictionaryDestination
    private(set) var librarySync: LibraryDictionarySync?
    /// Why the dictionary is not being written to disk, when the database could not be opened.
    let openError: String?

    private(set) var entries: [DictionaryEntry] = []
    var query = "" {
        didSet { reload() }
    }
    /// The last thing that went wrong, shown as an alert.
    var failure: String?

    init(store: (any DictionaryStore)? = nil) {
        if let store {
            self.store = DictionaryDestination(store)
            openError = nil
        } else {
            do {
                self.store = try DictionaryDestination(SQLiteDictionaryStore(url: Self.databaseURL()))
                openError = nil
            } catch {
                // Dictation still works; entries are then kept for this run only.
                Logger(subsystem: "app.reecho.mac", category: "dictionary")
                    .error("dictionary database unavailable: \(String(describing: error), privacy: .public)")
                self.store = DictionaryDestination(InMemoryDictionaryStore())
                openError = String(describing: error)
            }
        }
        reload()
    }

    /// `~/Library/Application Support/Reecho/Dictionary/dictionary.sqlite`.
    static func databaseURL() throws -> URL {
        try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Reecho/Dictionary/dictionary.sqlite")
    }

    func attachLibrary(_ location: StudioLibraryLocation) {
        librarySync = LibraryDictionarySync(location: location, destination: store) { [weak self] in self?.reload() }
    }

    func reload() {
        attempt { entries = try store.entries(matching: query) }
    }

    /// Saves a new or edited entry.
    /// - Returns: Why it was not saved, for the editor to show; `nil` when it was.
    func save(_ entry: DictionaryEntry) -> String? {
        do {
            var entry = entry
            entry.modifiedAt = Date()
            try store.save(entry)
            librarySync?.schedule()
            reload()
            return nil
        } catch {
            return String(describing: error)
        }
    }

    func delete(_ ids: Set<DictionaryEntry.ID>) {
        attempt {
            for id in ids { try store.delete(id) }
            librarySync?.schedule()
        }
        reload()
    }

    func removeCorrectionClaims(_ ids: [DictionaryEntry.ID]) -> String? {
        guard !ids.isEmpty else { return nil }
        defer {
            librarySync?.schedule()
            reload()
        }
        do {
            for id in ids { try store.delete(id) }
            return nil
        } catch {
            return String(describing: error)
        }
    }

    /// Adds the entries of a file.
    /// - Returns: A one-line summary, or `nil` when the file could not be read.
    func importFile(at url: URL) -> String? {
        var summary: DictionaryImportSummary?
        attempt {
            summary = try DictionaryTransfer.importing(try Data(contentsOf: url), into: store)
            librarySync?.schedule()
        }
        reload()
        return summary.map(Self.describe)
    }

    static func describe(_ summary: DictionaryImportSummary) -> String {
        var parts = ["\(summary.added) added"]
        if summary.updated > 0 { parts.append("\(summary.updated) updated") }
        if summary.skipped > 0 { parts.append("\(summary.skipped) skipped") }
        return parts.joined(separator: ", ")
    }

    /// The whole dictionary as an export file.
    func exportData() -> Data? {
        var data: Data?
        attempt { data = try DictionaryTransfer.export(try store.allEntries()) }
        return data
    }

    private func attempt(_ work: () throws -> Void) {
        do {
            try work()
        } catch {
            failure = String(describing: error)
        }
    }
}

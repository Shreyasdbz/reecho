// DictionaryTransfer.swift
// Import and export of the personal dictionary. Export is JSON. Import reads
// that JSON, and also a plain list or CSV (one entry per line: the term, then
// optionally its sounds-like spellings separated by semicolons, then
// optionally the replacement), so a word list from anywhere can be brought in.

import Foundation

/// What an import did.
public struct DictionaryImportSummary: Sendable, Equatable {
    /// Entries that were not in the dictionary before.
    public var added = 0
    /// Existing entries that gained aliases or a replacement.
    public var updated = 0
    /// Entries already present with nothing new, and lines that are not a valid entry.
    public var skipped = 0

    public init(added: Int = 0, updated: Int = 0, skipped: Int = 0) {
        self.added = added
        self.updated = updated
        self.skipped = skipped
    }
}

/// Why a file could not be imported.
public enum DictionaryTransferError: Error, Equatable, CustomStringConvertible {
    /// The file is JSON but not a Reecho dictionary.
    case unreadable
    /// The file was written by a newer version of Reecho.
    case newerFormat(Int)

    public var description: String {
        switch self {
        case .unreadable: "This file is not a dictionary Reecho can read."
        case .newerFormat: "This file was exported by a newer version of Reecho."
        }
    }
}

/// Reads and writes dictionary files.
public enum DictionaryTransfer {
    /// The JSON format this build writes.
    public static let formatVersion = 1

    private struct File: Codable {
        var version: Int
        var entries: [Item]
    }

    private struct Item: Codable {
        var term: String
        var aliases: [String]?
        var replacement: String?
    }

    /// The entries as a JSON document, sorted by term. Identifiers and dates are left out: a file is
    /// a list of words, not a copy of the database.
    public static func export(_ entries: [DictionaryEntry]) throws -> Data {
        let items = entries.sorted(by: DictionaryEntry.listOrder).map {
            Item(term: $0.term, aliases: $0.aliases.isEmpty ? nil : $0.aliases, replacement: $0.replacement)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(File(version: formatVersion, entries: items))
    }

    /// The entries in a file: the JSON written by `export`, or a plain list or CSV.
    /// Lines that are not an entry are left out; `importing` counts them.
    public static func parse(_ data: Data) throws -> [DictionaryEntry] {
        try candidates(in: data).compactMap { try? $0.validated() }
    }

    private static func candidates(in data: Data) throws -> [DictionaryEntry] {
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        // A JSON file that is not an export is not a list of words either.
        if text.hasPrefix("["), (try? JSONSerialization.jsonObject(with: Data(text.utf8))) != nil {
            throw DictionaryTransferError.unreadable
        }
        if text.hasPrefix("{") {
            guard let file = try? JSONDecoder().decode(File.self, from: Data(text.utf8)) else {
                throw DictionaryTransferError.unreadable
            }
            guard file.version <= formatVersion else { throw DictionaryTransferError.newerFormat(file.version) }
            return file.entries.map {
                DictionaryEntry(term: $0.term, aliases: $0.aliases ?? [], replacement: $0.replacement)
            }
        }
        var rows = text.split(whereSeparator: \.isNewline).map { fields(ofLine: String($0)) }
        // A header has more than one column; a single "word" on the first line is an entry.
        if let first = rows.first, first.count > 1, ["term", "word"].contains(DictionaryEntry.folded(first[0])) {
            rows.removeFirst()
        }
        return rows.map { row in
            DictionaryEntry(
                term: row[0], aliases: row.count > 1 ? row[1].split(separator: ";").map(String.init) : [],
                replacement: row.count > 2 ? row[2] : nil)
        }
    }

    /// Splits one CSV line at commas; a field in double quotes may contain commas, and `""` is a quote.
    static func fields(ofLine line: String) -> [String] {
        var fields = [""]
        var quoted = false
        let characters = Array(line)
        var index = 0
        while index < characters.count {
            let character = characters[index]
            index += 1
            if character == "\"" {
                if quoted, index < characters.count, characters[index] == "\"" {
                    fields[fields.count - 1].append("\"")
                    index += 1
                } else {
                    quoted.toggle()
                }
            } else if character == ",", !quoted {
                fields.append("")
            } else {
                fields[fields.count - 1].append(character)
            }
        }
        return fields
    }

    /// Adds the entries of a file to a store. A term that is already present keeps its entry and
    /// gains the file's new aliases and, when the file has one, its replacement.
    public static func importing(_ data: Data, into store: any DictionaryStore, at date: Date = Date()) throws
        -> DictionaryImportSummary
    {
        var summary = DictionaryImportSummary()
        var existing: [String: DictionaryEntry] = [:]
        for entry in try store.allEntries() { existing[DictionaryEntry.folded(entry.term)] = entry }
        for candidate in try candidates(in: data) {
            guard let incoming = try? candidate.validated() else {
                summary.skipped += 1
                continue
            }
            let key = DictionaryEntry.folded(incoming.term)
            guard var current = existing[key] else {
                let saved = try store.save(
                    DictionaryEntry(
                        term: incoming.term, aliases: incoming.aliases, replacement: incoming.replacement,
                        createdAt: date))
                existing[key] = saved
                summary.added += 1
                continue
            }
            let before = current
            current.aliases += incoming.aliases
            if let replacement = incoming.replacement { current.replacement = replacement }
            current = try current.validated()
            guard current != before else {
                summary.skipped += 1
                continue
            }
            current.modifiedAt = date
            existing[key] = try store.save(current)
            summary.updated += 1
        }
        return summary
    }
}

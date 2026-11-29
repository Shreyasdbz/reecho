// DictionaryEntry.swift
// The personal dictionary as data: what one entry holds, the rules an entry
// has to meet, and the protocol a storage engine implements.
// `SQLiteDictionaryStore` is the engine the app uses; `InMemoryDictionaryStore`
// is the reference for the protocol and the fallback when the database cannot
// be opened. See ADR 0007 for how entries are applied to a transcript.

import Foundation

/// One word or phrase the user wants written their way.
public struct DictionaryEntry: Sendable, Equatable, Identifiable {
    /// Longest term, alias or replacement that is accepted, in characters.
    public static let maximumLength = 100

    /// Stable across devices, so a sync engine can use it as the record name.
    public let id: UUID
    /// The word or phrase as it should be written, for example `Saoirse` or `kubectl`.
    public var term: String
    /// Other spellings the speech engine produces for the term ("sounds like"), for example `seersha`.
    public var aliases: [String]
    /// Text written instead of the term when it is recognized. `nil` writes the term itself.
    public var replacement: String?
    public let createdAt: Date
    /// When the entry last changed; what a sync engine compares to pick the newer copy.
    public var modifiedAt: Date

    public init(
        id: UUID = UUID(), term: String, aliases: [String] = [], replacement: String? = nil, createdAt: Date = Date(),
        modifiedAt: Date? = nil
    ) {
        self.id = id
        self.term = term
        self.aliases = aliases
        self.replacement = replacement
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt ?? createdAt
    }

    /// The text that ends up in the transcript.
    public var written: String { replacement ?? term }

    /// Whether the editor needs a matchable alternate spelling before saving this replacement.
    public var replacementNeedsSoundsLike: Bool {
        guard let replacement, !replacement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return false
        }
        return !([term] + aliases).contains {
            VocabularyMatcher.isMatchable($0.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// The form of a term that decides whether two entries are the same: case, diacritics and width
    /// do not matter.
    public static func folded(_ text: String) -> String {
        HistorySearch.folded(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Distinct, editable word suggestions from a transcript, in reading order.
    public static func suggestedTerms(in transcript: String, limit: Int = 24) -> [String] {
        guard limit > 0 else { return [] }
        var terms: [String] = []
        var seen = Set<String>()
        var pending: Range<String.Index>?
        func append(_ range: Range<String.Index>) {
            let word = suggestion(in: transcript, wordRange: range)
            guard word.count <= maximumLength,
                word.contains(where: { $0.isLetter }), seen.insert(folded(word)).inserted
            else { return }
            terms.append(word)
        }
        transcript.enumerateSubstrings(
            in: transcript.startIndex..<transcript.endIndex, options: [.byWords, .substringNotRequired]
        ) { _, range, _, stop in
            if let previous = pending {
                let gap = transcript[previous.upperBound..<range.lowerBound]
                let connector = gap.drop(while: { "+#".contains($0) })
                if connector == "-" || connector == "\u{2011}" || gap == "." {
                    pending = previous.lowerBound..<range.upperBound
                    return
                }
                append(previous)
                if terms.count == limit {
                    stop = true
                    return
                }
            }
            pending = range
        }
        if terms.count < limit, let pending { append(pending) }
        return terms
    }

    private static func suggestion(in text: String, wordRange: Range<String.Index>) -> String {
        var start = wordRange.lowerBound
        if start > text.startIndex {
            let prefix = text.index(before: start)
            let preceding = prefix == text.startIndex ? nil : text[text.index(before: prefix)]
            if ".+#-".contains(text[prefix]),
                preceding.map({ !$0.isLetter && !$0.isNumber && !".+#-".contains($0) }) ?? true
            {
                start = prefix
            }
        }
        var end = wordRange.upperBound
        while end < text.endIndex, "+#".contains(text[end]) {
            end = text.index(after: end)
        }
        // A final period is punctuation unless it closes dotted initials (U.S.).
        if end == wordRange.upperBound, end < text.endIndex, text[end] == "." {
            let afterPeriod = text.index(after: end)
            let initials = text[wordRange].split(separator: ".", omittingEmptySubsequences: false)
            if initials.count > 1, initials.allSatisfy({ $0.count == 1 && $0.first?.isLetter == true }),
                afterPeriod == text.endIndex || text[afterPeriod] != "."
            {
                end = afterPeriod
            }
        }
        return String(text[start..<end])
    }

    /// The entry with surrounding spaces removed, empty and repeated aliases dropped, and an empty
    /// replacement turned into none.
    /// - Throws: `DictionaryError` when the term has no letter or digit, or a field is too long.
    public func validated() throws -> DictionaryEntry {
        var entry = self
        entry.term = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard entry.term.contains(where: { $0.isLetter || $0.isNumber }) else { throw DictionaryError.emptyTerm }
        var seen: Set<String> = [Self.folded(entry.term)]
        entry.aliases = aliases.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { alias in
            alias.contains(where: { $0.isLetter || $0.isNumber }) && seen.insert(Self.folded(alias)).inserted
        }
        let replacement = replacement?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        entry.replacement = replacement.isEmpty ? nil : replacement
        for field in [entry.term] + entry.aliases + [replacement] where field.count > Self.maximumLength {
            throw DictionaryError.tooLong(field)
        }
        return entry
    }
}

/// How a dictionary entry customizes a transcript, for browsing the dictionary.
public enum DictionaryFilter: CaseIterable, Sendable {
    case all, alternateSpellings, replacements

    /// Whether this entry has the customization selected by the filter.
    public func includes(_ entry: DictionaryEntry) -> Bool {
        switch self {
        case .all: true
        case .alternateSpellings: !entry.aliases.isEmpty
        case .replacements: entry.replacement != nil
        }
    }
}

/// Why an entry was not saved.
public enum DictionaryError: Error, Equatable, CustomStringConvertible {
    /// The term has no letter or digit.
    case emptyTerm
    /// A term, alias or replacement is longer than `DictionaryEntry.maximumLength`.
    case tooLong(String)
    /// Another entry already has this term.
    case duplicate(String)

    public var description: String {
        switch self {
        case .emptyTerm: "Enter a word or phrase."
        case .tooLong: "Keep each field under \(DictionaryEntry.maximumLength) characters."
        case .duplicate(let term): "“\(term)” is already in the dictionary."
        }
    }
}

/// A storage engine for the personal dictionary. Safe to call from any thread: the pipeline reads
/// it while the Dictionary page edits it.
public protocol DictionaryStore: Sendable {
    /// Entries whose term, aliases or replacement contain every word of the query (see
    /// `HistorySearch`), sorted by term. An empty query returns every entry.
    func entries(matching query: String) throws -> [DictionaryEntry]
    /// Adds the entry, or replaces the one with the same identifier. The entry is validated first.
    /// - Throws: `DictionaryError.duplicate` when a different entry has the same term.
    /// - Returns: The entry as stored.
    @discardableResult func save(_ entry: DictionaryEntry) throws -> DictionaryEntry
    func delete(_ id: UUID) throws
    func deleteAll() throws
}

extension DictionaryStore {
    /// Every entry, sorted by term.
    public func allEntries() throws -> [DictionaryEntry] { try entries(matching: "") }
}

extension DictionaryEntry {
    /// Whether the entry matches the folded search terms.
    func matches(_ terms: [String]) -> Bool {
        let text = HistorySearch.folded(([term] + aliases + [replacement ?? ""]).joined(separator: "\n"))
        return HistorySearch.matches(folded: text, terms: terms)
    }

    /// The order entries are listed in: by term, ignoring case.
    static func listOrder(_ first: DictionaryEntry, _ second: DictionaryEntry) -> Bool {
        let comparison = first.term.localizedCaseInsensitiveCompare(second.term)
        return comparison == .orderedSame ? first.id.uuidString < second.id.uuidString : comparison == .orderedAscending
    }
}

/// `DictionaryStore` that lives in memory.
public final class InMemoryDictionaryStore: DictionaryStore, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [UUID: DictionaryEntry] = [:]

    public init(_ entries: [DictionaryEntry] = []) {
        for entry in entries { stored[entry.id] = entry }
    }

    public func entries(matching query: String) throws -> [DictionaryEntry] {
        let terms = HistorySearch.terms(of: query)
        return lock.withLock { stored.values.filter { $0.matches(terms) } }.sorted(by: DictionaryEntry.listOrder)
    }

    @discardableResult public func save(_ entry: DictionaryEntry) throws -> DictionaryEntry {
        let entry = try entry.validated()
        let key = DictionaryEntry.folded(entry.term)
        return try lock.withLock {
            guard !stored.values.contains(where: { $0.id != entry.id && DictionaryEntry.folded($0.term) == key })
            else { throw DictionaryError.duplicate(entry.term) }
            stored[entry.id] = entry
            return entry
        }
    }

    public func delete(_ id: UUID) throws {
        lock.withLock { stored[id] = nil }
    }

    public func deleteAll() throws {
        lock.withLock { stored.removeAll() }
    }
}

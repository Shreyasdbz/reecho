// HistoryStore.swift
// The transcript history as data: what one entry holds, how long entries are
// kept, and the protocol a storage engine implements. `SQLiteHistoryStore` is
// the engine the app uses; `InMemoryHistoryStore` is the reference for the
// protocol and the fallback when the database cannot be opened. Audio is never
// part of an entry.

import Foundation

/// What became of a transcript after it was written to the history.
public enum HistoryDelivery: String, Sendable, Equatable, CaseIterable {
    /// Written before insertion; the outcome is not known yet.
    case pending
    /// The text was put into the target app.
    case inserted
    /// Insertion was refused or failed; the text is only in the history.
    case failed
    /// The app stopped before the outcome was recorded (a crash or a kill during insertion).
    case interrupted
}

/// Delivery filters for browsing transcripts.
public enum HistoryFilter: CaseIterable, Sendable {
    case all, inserted, notInserted

    var deliveries: [HistoryDelivery] {
        switch self {
        case .all: HistoryDelivery.allCases
        case .inserted: [.inserted]
        case .notInserted: [.failed, .interrupted]
        }
    }
}

/// One transcript in the history.
public struct HistoryEntry: Sendable, Equatable, Identifiable {
    /// Stable across devices, so a sync engine can use it as the record name.
    public let id: UUID
    public let createdAt: Date
    /// When the entry last changed; what a sync engine compares to pick the newer copy.
    public var modifiedAt: Date
    public let text: String
    /// Number of words in the transcript, with linguistic boundaries for scripts without spaces.
    public var wordCount: Int {
        var count = 0
        text.enumerateSubstrings(in: text.startIndex..<text.endIndex, options: [.byWords, .substringNotRequired]) {
            _, _, _, _ in count += 1
        }
        return count
    }
    public var delivery: HistoryDelivery
    /// How the insertion ended in words, such as the reason it failed. Never contains the transcript.
    public var detail: String?
    /// Bundle identifier of the app the text was meant for, when known.
    public var targetApp: String?

    public init(
        id: UUID = UUID(), createdAt: Date, modifiedAt: Date? = nil, text: String,
        delivery: HistoryDelivery = .pending, detail: String? = nil, targetApp: String? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt ?? createdAt
        self.text = text
        self.delivery = delivery
        self.detail = detail
        self.targetApp = targetApp
    }
}

/// How long transcripts stay in the history.
public enum HistoryRetention: Sendable, Equatable, Hashable {
    /// Nothing stays once it is inserted. A transcript that was not inserted is kept until it is
    /// pasted, deleted or replaced by the next dictation, so that it cannot be lost.
    case nothing
    /// Entries older than this many days are deleted.
    case days(Int)
    case forever

    /// The choices offered in settings.
    public static let choices: [HistoryRetention] = [.nothing, .days(1), .days(7), .days(30), .days(90), .forever]
    /// Used until the user picks one.
    public static let standard = HistoryRetention.days(30)

    /// The form kept in user defaults: `nothing`, `forever` or the number of days.
    public var storedValue: String {
        switch self {
        case .nothing: "nothing"
        case .days(let days): String(days)
        case .forever: "forever"
        }
    }

    /// Reads `storedValue`; `nil` for anything else.
    public init?(storedValue: String) {
        switch storedValue {
        case "nothing": self = .nothing
        case "forever": self = .forever
        default:
            guard let days = Int(storedValue), days > 0 else { return nil }
            self = .days(days)
        }
    }

    /// The name shown in settings.
    public var title: String {
        switch self {
        case .nothing: "Keep nothing"
        case .days(1): "1 day"
        case .days(let days): "\(days) days"
        case .forever: "Forever"
        }
    }
}

/// Text matching for history search: case, diacritics and width do not matter, and every word of the
/// query has to occur somewhere in the transcript.
public enum HistorySearch {
    /// The form of a text that is compared: "Café" and "CAFE" fold to the same string.
    public static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// The words of a query, folded. An empty result matches every entry.
    public static func terms(of query: String) -> [String] {
        folded(query).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Whether a folded transcript contains every term.
    public static func matches(folded text: String, terms: [String]) -> Bool {
        terms.allSatisfy { text.contains($0) }
    }
}

/// A storage engine for the transcript history. Calls come from one actor at a time.
///
/// `add` returns only once the entry would survive the process being killed; the dictation
/// controller relies on that to write a transcript before insertion is attempted.
public protocol HistoryStore: AnyObject {
    /// Stores a new entry durably.
    func add(_ entry: HistoryEntry) throws
    /// Records what became of an entry. Does nothing when the entry no longer exists.
    func setDelivery(_ delivery: HistoryDelivery, detail: String?, targetApp: String?, of id: UUID, at date: Date)
        throws
    /// Entries that match the query (see `HistorySearch`), newest first.
    func entries(matching query: String, filter: HistoryFilter, limit: Int) throws -> [HistoryEntry]
    func delete(_ id: UUID) throws
    /// Deletes every entry except the one with the given identifier.
    func deleteAll(except id: UUID?) throws
    func deleteEntries(createdBefore date: Date) throws
    /// Deletes the entries with the given delivery.
    func deleteEntries(with delivery: HistoryDelivery) throws
    /// Marks entries that are still pending as interrupted: called at launch, when no insertion can be under way.
    func interruptPending(at date: Date) throws
}

extension HistoryStore {
    /// Entries matching the query regardless of delivery outcome.
    public func entries(matching query: String, limit: Int) throws -> [HistoryEntry] {
        try entries(matching: query, filter: .all, limit: limit)
    }

    /// The most recent entry.
    public func newest() throws -> HistoryEntry? {
        try entries(matching: "", limit: 1).first
    }
}

/// Keeps the history in memory. Nothing survives the process.
public final class InMemoryHistoryStore: HistoryStore {
    private var stored: [HistoryEntry] = []

    public init() {}

    public func add(_ entry: HistoryEntry) {
        stored.append(entry)
    }

    public func setDelivery(
        _ delivery: HistoryDelivery, detail: String?, targetApp: String?, of id: UUID, at date: Date
    ) {
        guard let index = stored.firstIndex(where: { $0.id == id }) else { return }
        stored[index].delivery = delivery
        stored[index].detail = detail
        stored[index].targetApp = targetApp
        stored[index].modifiedAt = date
    }

    public func entries(matching query: String, filter: HistoryFilter = .all, limit: Int) -> [HistoryEntry] {
        let terms = HistorySearch.terms(of: query)
        let deliveries = filter.deliveries
        // Entries with the same time keep the order they were added in, newest first.
        let newestFirst = stored.enumerated().sorted {
            ($0.element.createdAt, $0.offset) > ($1.element.createdAt, $1.offset)
        }
        return Array(
            newestFirst.map(\.element)
                .filter {
                    deliveries.contains($0.delivery)
                        && HistorySearch.matches(folded: HistorySearch.folded($0.text), terms: terms)
                }
                .prefix(max(limit, 0)))
    }

    public func delete(_ id: UUID) {
        stored.removeAll { $0.id == id }
    }

    public func deleteAll(except id: UUID?) {
        stored.removeAll { $0.id != id }
    }

    public func deleteEntries(createdBefore date: Date) {
        stored.removeAll { $0.createdAt < date }
    }

    public func deleteEntries(with delivery: HistoryDelivery) {
        stored.removeAll { $0.delivery == delivery }
    }

    public func interruptPending(at date: Date) {
        for index in stored.indices where stored[index].delivery == .pending {
            stored[index].delivery = .interrupted
            stored[index].modifiedAt = date
        }
    }
}

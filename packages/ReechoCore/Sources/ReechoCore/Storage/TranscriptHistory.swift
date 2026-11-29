// TranscriptHistory.swift
// The history as the app uses it: the dictation controller records each
// transcript here before insertion and the outcome after it, the history
// window searches and deletes, and paste-last re-inserts the most recent
// transcript. Retention is applied here, on top of whichever `HistoryStore`
// holds the entries.

import Foundation
import Observation

/// The transcript history: recording, retention, search, deletion and paste-last.
@MainActor
@Observable
public final class TranscriptHistory: TranscriptHistoryRecording {
    /// The most recent transcript of this run of the app, kept in memory so paste-last works even
    /// when retention keeps nothing on disk.
    public private(set) var last: String?
    /// Changes whenever the stored entries may have changed; views re-run their query when it does.
    public private(set) var revision = 0
    /// The last storage error, for the menu; `nil` after an operation that worked.
    public private(set) var lastError: String?
    /// How long entries are kept. Setting it applies it at once.
    public var retention: HistoryRetention {
        didSet { if retention != oldValue { attempt { try applyRetention() } } }
    }

    @ObservationIgnored private let store: any HistoryStore
    @ObservationIgnored private let now: () -> Date
    /// The entry of `last`, when it is in the store.
    @ObservationIgnored private var lastID: UUID?

    /// - Parameters:
    ///   - store: Holds the entries.
    ///   - now: The clock, replaceable in tests.
    public init(
        store: any HistoryStore, retention: HistoryRetention = .standard, now: @escaping () -> Date = Date.init
    ) {
        self.store = store
        self.retention = retention
        self.now = now
        // Nothing is being inserted at launch: an entry still pending was cut off by a crash or a kill.
        attempt {
            try store.interruptPending(at: now())
            try applyRetention()
        }
    }

    // MARK: Recording

    @discardableResult
    public func record(_ transcript: String) -> UUID? {
        let entry = HistoryEntry(createdAt: now(), text: transcript)
        last = transcript
        lastID = nil
        attempt {
            try store.add(entry)
            lastID = entry.id
            try applyRetention(keeping: entry.id)
        }
        return lastID
    }

    public func finish(_ id: UUID?, outcome: InsertionOutcome) {
        guard let id else { return }
        if retention == .nothing, outcome.isInserted, last == nil, let recovered = newestStored(), recovered.id == id {
            // Retention removes the recovered row once it reaches an app, but Paste Last still needs its text.
            last = recovered.text
            lastID = recovered.id
        }
        attempt {
            try store.setDelivery(
                outcome.isInserted ? .inserted : .failed, detail: outcome.failureReason,
                targetApp: outcome.target.bundleIdentifier, of: id, at: now())
            try applyRetention()
        }
    }

    // MARK: Reading and deleting

    /// Entries whose text contains every word of `query`, newest first. An empty query lists everything.
    public func entries(matching query: String = "", filter: HistoryFilter = .all, limit: Int = 500) -> [HistoryEntry] {
        let entries = read { try store.entries(matching: query, filter: filter, limit: limit) } ?? []
        guard let retentionCutoff else { return entries }
        return entries.filter { $0.createdAt >= retentionCutoff }
    }

    private var retentionCutoff: Date? {
        // An entry past its retention is not shown, even before the next write removes it.
        guard case .days(let days) = retention else { return nil }
        return now().addingTimeInterval(-Double(days) * 86_400)
    }

    public func delete(_ id: UUID) {
        if id == lastID { forgetLast() }
        attempt { try store.delete(id) }
    }

    /// Deletes every entry, and the transcript held in memory with them.
    public func deleteAll() {
        forgetLast()
        attempt { try store.deleteAll(except: nil) }
    }

    private func forgetLast() {
        last = nil
        lastID = nil
    }

    // MARK: Paste-last

    /// The text paste-last inserts: the last transcript of this run, or the newest stored entry after a relaunch.
    public var lastTranscript: String? {
        last ?? newestStored()?.text
    }

    /// The latest text and whether History can show its stored entry.
    public var recentTranscript: (text: String, appearsInHistory: Bool)? {
        _ = revision
        let newest = newestStored()
        guard let text = last ?? newest?.text else { return nil }
        let appearsInHistory =
            newest.map {
                (last == nil || $0.id == lastID) && $0.createdAt >= (retentionCutoff ?? .distantPast)
            } ?? false
        return (text, appearsInHistory)
    }

    /// Inserts the most recent transcript again, through the controller's insertion chain. An entry
    /// that had not been inserted is marked inserted when this succeeds.
    /// - Returns: The outcome of the insertion, or `nil` when there is nothing to paste or a dictation is under way.
    @discardableResult
    public func pasteLast(through controller: DictationController) async -> InsertionOutcome? {
        let entry = last == nil ? newestStored() : nil
        guard let text = last ?? entry?.text else { return nil }
        if let entry {
            // Keeping nothing removes the entry once it is inserted; the text stays pasteable for this run.
            last = entry.text
            lastID = entry.id
        }
        return await controller.reinsert(transcript: text, entry: lastID)
    }

    private func newestStored() -> HistoryEntry? {
        read { try store.newest() } ?? nil
    }

    // MARK: Retention

    /// - Parameter current: The entry being inserted right now, which is never removed.
    private func applyRetention(keeping current: UUID? = nil) throws {
        switch retention {
        case .forever:
            break
        case .days(let days):
            try store.deleteEntries(createdBefore: now().addingTimeInterval(-Double(days) * 86_400))
        case .nothing:
            // Only a transcript that never reached an app stays, and only the most recent one.
            try store.deleteEntries(with: .inserted)
            try store.deleteAll(except: current ?? store.newest()?.id)
        }
    }

    /// Runs a change to the store, then tells the views to query again.
    private func attempt(_ work: () throws -> Void) {
        read(work)
        revision += 1
    }

    /// Runs a store operation. Observed state changes only when the error state does, so a view may
    /// call this while it renders.
    @discardableResult
    private func read<Result>(_ work: () throws -> Result) -> Result? {
        do {
            let result = try work()
            if lastError != nil { lastError = nil }
            return result
        } catch {
            let message = String(describing: error)
            if lastError != message { lastError = message }
            return nil
        }
    }
}

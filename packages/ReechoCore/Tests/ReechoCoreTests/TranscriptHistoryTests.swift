import Foundation
import Testing

@testable import ReechoCore

private actor ScriptedInserter: DictationTextInserting {
    private var statuses: [InsertionOutcome.Status]
    private(set) var texts: [String] = []
    /// Runs while the insertion is in flight, with the text being inserted.
    private let during: (@MainActor @Sendable (String) -> Void)?

    init(_ statuses: [InsertionOutcome.Status], during: (@MainActor @Sendable (String) -> Void)? = nil) {
        self.statuses = statuses
        self.during = during
    }

    func insert(_ text: String) async -> InsertionOutcome {
        texts.append(text)
        await during?(text)
        let status = statuses.count > 1 ? statuses.removeFirst() : statuses[0]
        return InsertionOutcome(status: status, target: InsertionTarget(bundleIdentifier: "com.example.editor"))
    }
}

/// A store whose every operation fails, as a full disk would make it.
private final class BrokenStore: HistoryStore {
    struct Full: Error, CustomStringConvertible {
        var description: String { "disk full" }
    }
    func add(_ entry: HistoryEntry) throws { throw Full() }
    func setDelivery(_ delivery: HistoryDelivery, detail: String?, targetApp: String?, of id: UUID, at date: Date)
        throws
    { throw Full() }
    func entries(matching query: String, filter: HistoryFilter, limit: Int) throws -> [HistoryEntry] { throw Full() }
    func delete(_ id: UUID) throws { throw Full() }
    func deleteAll(except id: UUID?) throws { throw Full() }
    func deleteEntries(createdBefore date: Date) throws { throw Full() }
    func deleteEntries(with delivery: HistoryDelivery) throws { throw Full() }
    func interruptPending(at date: Date) throws { throw Full() }
}

@MainActor
private final class Clock {
    var now = Date(timeIntervalSince1970: 1_700_000_000)
    func advance(days: Double) { now += days * 86_400 }
}

private let inserted = InsertionOutcome.Status.inserted(by: .accessibility, verified: true)

@MainActor
@Suite struct TranscriptHistoryTests {
    private let clock = Clock()
    private let store = InMemoryHistoryStore()

    private func history(_ retention: HistoryRetention = .forever, store: (any HistoryStore)? = nil)
        -> TranscriptHistory
    {
        TranscriptHistory(store: store ?? self.store, retention: retention, now: { [clock] in clock.now })
    }

    private func controller(_ history: TranscriptHistory, inserter: ScriptedInserter) -> DictationController {
        DictationController(inserter: inserter, history: history)
    }

    @Test func theEntryIsStoredBeforeInsertionAndTheOutcomeAfterIt() async {
        let history = history()
        let seen = Seen()
        let inserter = ScriptedInserter([inserted]) { _ in seen.entries = history.entries() }
        await controller(history, inserter: inserter).dictate(transcript: "hello world")

        let during = seen.entries
        #expect(during.map(\.text) == ["hello world"])
        #expect(during.map(\.delivery) == [.pending])
        let after = history.entries()
        #expect(after.map(\.delivery) == [.inserted])
        #expect(after[0].targetApp == "com.example.editor")
        #expect(after[0].detail == nil)
        #expect(history.last == "hello world")
    }

    @Test func aRefusedInsertionKeepsTheTextWithTheReason() async {
        let history = history()
        let controller = controller(history, inserter: ScriptedInserter([.refused(.secureField)]))
        await controller.dictate(transcript: "my words")
        let entry = history.entries()[0]
        #expect(entry.text == "my words")
        #expect(entry.delivery == .failed)
        #expect(entry.detail == "Not inserted: the focused field is a password field")
        #expect(controller.state == .failed(reason: "Not inserted: the focused field is a password field"))
    }

    @Test func anEntryLeftPendingByAKillIsMarkedInterruptedAtTheNextLaunch() {
        // The first run records and is killed before the outcome.
        history().record("cut off mid-insertion")
        #expect(store.entries(matching: "", limit: 5).map(\.delivery) == [.pending])
        let relaunched = history()
        #expect(relaunched.entries().map(\.delivery) == [.interrupted])
        #expect(relaunched.last == nil)
        #expect(relaunched.lastTranscript == "cut off mid-insertion")
        #expect(relaunched.recentTranscript?.appearsInHistory == true)
    }

    @Test func pasteLastReinsertsTheLastTranscriptAndMarksAFailedOneInserted() async {
        let history = history()
        let inserter = ScriptedInserter([.refused(.secureField), inserted, .failed])
        let controller = controller(history, inserter: inserter)
        #expect(await history.pasteLast(through: controller) == nil)

        await controller.dictate(transcript: "second try")
        #expect(history.entries().map(\.delivery) == [.failed])
        let outcome = await history.pasteLast(through: controller)
        #expect(outcome?.isInserted == true)
        #expect(await inserter.texts == ["second try", "second try"])
        #expect(history.entries().map(\.delivery) == [.inserted])
        #expect(history.entries().count == 1)
        #expect(controller.state == .idle)

        // A paste that fails does not turn an inserted entry back into a failed one.
        #expect(await history.pasteLast(through: controller)?.isInserted == false)
        #expect(history.entries().map(\.delivery) == [.inserted])
        #expect(controller.state == .failed(reason: "Not inserted ()"))
    }

    @Test func pasteLastAfterARelaunchUsesTheNewestStoredEntry() async {
        history().record("from the last run")
        let history = history()
        let inserter = ScriptedInserter([inserted])
        #expect(await history.pasteLast(through: controller(history, inserter: inserter))?.isInserted == true)
        #expect(await inserter.texts == ["from the last run"])
        #expect(history.entries().map(\.delivery) == [.inserted])
    }

    @Test func aRecoveredTranscriptCanBePastedAgainWhenNothingIsKept() async {
        history().record("cut off by a kill")
        let history = history(.nothing)
        let controller = controller(history, inserter: ScriptedInserter([inserted, inserted]))
        #expect(await history.pasteLast(through: controller)?.isInserted == true)
        #expect(history.entries().isEmpty)
        #expect(await history.pasteLast(through: controller)?.isInserted == true)
        history.deleteAll()
        #expect(await history.pasteLast(through: controller) == nil)
    }

    @Test func reinsertingRecoveredHistoryKeepsPasteLastAvailableWhenNothingIsKept() async throws {
        history(.nothing).record("cut off by a kill")
        let history = history(.nothing)
        let entry = try #require(history.entries().first)
        #expect(entry.delivery == .interrupted)
        #expect(history.last == nil)
        let inserter = ScriptedInserter([.refused(.secureField), inserted, inserted])
        let controller = controller(history, inserter: inserter)

        #expect(await controller.reinsert(transcript: entry.text, entry: entry.id)?.isInserted == false)
        #expect(history.entries() == [entry])
        #expect(history.last == nil)
        #expect(await controller.reinsert(transcript: entry.text, entry: entry.id)?.isInserted == true)
        #expect(history.entries().isEmpty)
        #expect(history.recentTranscript?.appearsInHistory == false)
        #expect(await history.pasteLast(through: controller)?.isInserted == true)
        #expect(await inserter.texts == [entry.text, entry.text, entry.text])
    }

    @Test func anEntryPastItsRetentionIsNotListedEvenBeforeItIsRemoved() {
        let history = history(.days(7))
        history.record("old")
        clock.advance(days: 8)
        #expect(history.entries().isEmpty)
        #expect(history.recentTranscript?.appearsInHistory == false)
    }

    @Test func pasteLastDoesNothingDuringADictation() async {
        let history = history()
        history.record("earlier")
        let controller = controller(history, inserter: ScriptedInserter([inserted]))
        controller.handle(.startRequested)
        #expect(await history.pasteLast(through: controller) == nil)
        #expect(controller.state == .recording)
        #expect(await controller.reinsert(transcript: "", entry: nil) == nil)
    }

    @Test func retentionInDaysDropsOlderEntries() {
        let history = history(.days(7))
        history.record("old")
        clock.advance(days: 6)
        history.record("recent")
        #expect(history.entries().map(\.text) == ["recent", "old"])
        clock.advance(days: 2)
        history.record("new")
        #expect(history.entries().map(\.text) == ["new", "recent"])
        history.retention = .days(1)
        #expect(history.entries().map(\.text) == ["new"])
        // Applied at launch too.
        clock.advance(days: 3)
        #expect(self.history(.days(1)).entries().isEmpty)
    }

    @Test func keepNothingKeepsOnlyATranscriptThatWasNotInserted() async {
        let history = history(.nothing)
        let seen = Seen()
        let inserter = ScriptedInserter([inserted, .failed, .failed, inserted]) { _ in
            seen.entries = history.entries()
        }
        let controller = controller(history, inserter: inserter)

        // Still written before insertion, so a crash cannot lose it; gone once it is inserted.
        await controller.dictate(transcript: "one")
        #expect(seen.entries.map(\.text) == ["one"])
        #expect(history.entries().isEmpty)
        #expect(history.lastTranscript == "one")
        #expect(history.recentTranscript?.text == "one")
        #expect(history.recentTranscript?.appearsInHistory == false)

        await controller.dictate(transcript: "two")
        #expect(history.entries().map(\.text) == ["two"])
        #expect(history.recentTranscript?.appearsInHistory == true)
        await controller.dictate(transcript: "three")
        #expect(history.entries().map(\.text) == ["three"])
        #expect(await history.pasteLast(through: controller)?.isInserted == true)
        #expect(history.entries().isEmpty)
    }

    @Test func switchingToKeepNothingClearsWhatWasInserted() async {
        let history = history()
        let controller = controller(history, inserter: ScriptedInserter([inserted, .failed, .failed]))
        for text in ["a", "b", "c"] { await controller.dictate(transcript: text) }
        let before = history.revision
        history.retention = .nothing
        #expect(history.entries().map(\.text) == ["c"])
        #expect(history.revision > before)
        history.retention = .nothing
        #expect(history.revision == before + 1)
    }

    @Test func deleteOneAndDeleteAll() {
        let history = history()
        history.record("first")
        let second = history.record("second")
        let first = history.entries(matching: "first")[0].id
        history.delete(first)
        #expect(history.entries().map(\.text) == ["second"])
        #expect(history.lastTranscript == "second")
        history.delete(second ?? UUID())
        #expect(history.lastTranscript == nil)

        history.record("third")
        history.record("fourth")
        history.deleteAll()
        #expect(history.entries().isEmpty)
        #expect(history.last == nil)
        #expect(history.lastTranscript == nil)
    }

    @Test func searchGoesThroughTheStore() {
        let history = history()
        for text in ["Buy milk", "Call Zoë", "buy bread"] { history.record(text) }
        #expect(history.entries(matching: "BUY").map(\.text) == ["buy bread", "Buy milk"])
        #expect(history.entries(matching: "zoe").map(\.text) == ["Call Zoë"])
        #expect(history.entries(limit: 1).map(\.text) == ["buy bread"])
    }

    @Test func aStoreThatFailsStillLeavesTheTranscriptForPasteLast() async {
        let history = history(.nothing, store: BrokenStore())
        #expect(history.lastError == "disk full")
        let inserter = ScriptedInserter([inserted])
        let controller = controller(history, inserter: inserter)
        await controller.dictate(transcript: "not on disk")
        #expect(controller.state == .idle)
        #expect(history.lastError == "disk full")
        #expect(history.entries().isEmpty)
        #expect(history.lastTranscript == "not on disk")
        #expect(await history.pasteLast(through: controller)?.isInserted == true)
        #expect(await inserter.texts == ["not on disk", "not on disk"])
        history.deleteAll()
        #expect(history.lastTranscript == nil)
    }

    @Test func anErrorIsClearedByTheNextOperationThatWorks() {
        let history = history()
        #expect(history.lastError == nil)
        #expect(self.history(store: BrokenStore()).lastError != nil)
    }

    @Test func theStandInHistoryRemembersTheLastTranscriptAndOutcome() async {
        let stand = LastTranscriptStore()
        let controller = DictationController(inserter: ScriptedInserter([.failed]), history: stand)
        await controller.dictate(transcript: "kept")
        #expect(stand.last == "kept")
        #expect(stand.lastOutcome?.status == .failed)
        stand.record("next")
        #expect(stand.lastOutcome == nil)
    }
}

@MainActor
private final class Seen {
    var entries: [HistoryEntry] = []
}

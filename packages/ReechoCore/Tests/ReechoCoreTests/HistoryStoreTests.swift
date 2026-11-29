import Foundation
import Testing

@testable import ReechoCore

/// A database file in a directory of its own, removed when the test is done.
final class TemporaryDatabase {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("reecho-\(UUID().uuidString)")
    var url: URL { directory.appendingPathComponent("History/history.sqlite") }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }
}

private func date(_ seconds: Double) -> Date { Date(timeIntervalSince1970: 1_700_000_000 + seconds) }

/// The protocol's behaviour, checked against every engine.
@Suite struct HistoryStoreTests {
    enum Engine: CaseIterable {
        case memory
        case sqlite
    }

    private let database = TemporaryDatabase()

    private func store(_ engine: Engine) throws -> any HistoryStore {
        switch engine {
        case .memory:
            return InMemoryHistoryStore()
        case .sqlite:
            #if canImport(SQLite3)
                return try SQLiteHistoryStore(url: database.url)
            #else
                return InMemoryHistoryStore()
            #endif
        }
    }

    @Test(arguments: Engine.allCases)
    func listsNewestFirstAndKeepsEveryField(engine: Engine) throws {
        let store = try store(engine)
        #expect(try store.newest() == nil)
        let first = HistoryEntry(createdAt: date(0), text: "first\nline two 🎉")
        let second = HistoryEntry(
            createdAt: date(1), modifiedAt: date(2), text: "second", delivery: .failed, detail: "no field",
            targetApp: "com.example.app")
        let sameTime = HistoryEntry(createdAt: date(1), text: "third")
        for entry in [first, second, sameTime] { try store.add(entry) }
        #expect(try store.entries(matching: "", limit: 10) == [sameTime, second, first])
        #expect(try store.entries(matching: "", limit: 2) == [sameTime, second])
        #expect(try store.entries(matching: "", limit: -1) == [])
        #expect(try store.newest() == sameTime)
    }

    @Test(arguments: Engine.allCases)
    func searchIgnoresCaseAndAccentsAndNeedsEveryWord(engine: Engine) throws {
        let store = try store(engine)
        let texts = ["Zoë's naïve café in Kraków", "The quick brown fox", "100% sure_thing, a\\b", "Ｆｕｌｌ width"]
        for (offset, text) in texts.enumerated() {
            try store.add(HistoryEntry(createdAt: date(Double(offset)), text: text))
        }
        func found(_ query: String) throws -> [String] { try store.entries(matching: query, limit: 10).map(\.text) }
        #expect(try found("CAFE") == [texts[0]])
        #expect(try found("krakow zoe") == [texts[0]])
        #expect(try found("quick  FOX") == [texts[1]])
        #expect(try found("quick cat") == [])
        #expect(try found("  ").count == 4)
        // LIKE wildcards in the query are text, not patterns.
        #expect(try found("%") == [texts[2]])
        #expect(try found("_") == [texts[2]])
        #expect(try found("a\\b") == [texts[2]])
        #expect(try found("full") == [texts[3]])
        #expect(try found("café") == [texts[0]])
    }

    @Test(arguments: Engine.allCases)
    func appliesDeliveryFilterBeforeLimitAndAlongsideSearch(engine: Engine) throws {
        let store = try store(engine)
        let failed = HistoryEntry(createdAt: date(0), text: "Café note", delivery: .failed)
        let interrupted = HistoryEntry(createdAt: date(1), text: "Other words", delivery: .interrupted)
        let inserted = HistoryEntry(createdAt: date(2), text: "Café done", delivery: .inserted)
        let pending = HistoryEntry(createdAt: date(3), text: "New café note")
        for entry in [failed, interrupted, inserted, pending] { try store.add(entry) }
        #expect(try store.entries(matching: "cafe", filter: .notInserted, limit: 1) == [failed])
        #expect(try store.entries(matching: "", filter: .notInserted, limit: 10) == [interrupted, failed])
        #expect(try store.entries(matching: "CAFE", filter: .inserted, limit: 1) == [inserted])
        #expect(try store.entries(matching: "cafe", filter: .all, limit: 1) == [pending])
    }

    @Test func countsWordsWithoutCountingStandalonePunctuation() {
        #expect(HistoryEntry(createdAt: date(0), text: "Saoirse’s notes,\nfrom the café! 🎉").wordCount == 5)
        #expect(HistoryEntry(createdAt: date(0), text: "… 🎉").wordCount == 0)
    }

    @Test func historyTimestampUsesOneUnitThenCalendarLabelsAndAnAbsoluteDate() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let locale = Locale(identifier: "en_US")
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 6, day: 8, hour: 14)))
        func label(secondsAgo: TimeInterval) -> String {
            HistoryTimestamp.label(
                for: now.addingTimeInterval(-secondsAgo), relativeTo: now, calendar: calendar, locale: locale)
        }
        #expect(label(secondsAgo: 12 * 60 + 11) == "12 min. ago")
        #expect(label(secondsAgo: 2 * 3600 + 40 * 60) == "2 hr. ago")
        #expect(label(secondsAgo: 30).lowercased() == "this minute")
        #expect(label(secondsAgo: 86_400) == "Yesterday")
        #expect(label(secondsAgo: 7 * 86_400) == "7 days ago")
        #expect(label(secondsAgo: 8 * 86_400) == "May 31, 2026")
    }

    @Test(arguments: Engine.allCases)
    func recordsDeliveryAndDeletes(engine: Engine) throws {
        let store = try store(engine)
        let entries = (0..<5).map { HistoryEntry(createdAt: date(Double($0)), text: "entry \($0)") }
        for entry in entries { try store.add(entry) }

        try store.setDelivery(.inserted, detail: nil, targetApp: "com.apple.TextEdit", of: entries[0].id, at: date(9))
        try store.setDelivery(.failed, detail: "password field", targetApp: nil, of: entries[1].id, at: date(9))
        try store.setDelivery(.inserted, detail: nil, targetApp: nil, of: UUID(), at: date(9))
        try store.interruptPending(at: date(10))
        let all = try store.entries(matching: "", limit: 10)
        #expect(all.map(\.delivery) == [.interrupted, .interrupted, .interrupted, .failed, .inserted])
        #expect(all.map(\.modifiedAt) == [date(10), date(10), date(10), date(9), date(9)])
        #expect(all[3].detail == "password field")
        #expect(all[4].targetApp == "com.apple.TextEdit")

        try store.delete(entries[4].id)
        try store.deleteEntries(with: .inserted)
        #expect(try store.entries(matching: "", limit: 10).map(\.text) == ["entry 3", "entry 2", "entry 1"])
        try store.deleteEntries(createdBefore: date(2))
        #expect(try store.entries(matching: "", limit: 10).map(\.text) == ["entry 3", "entry 2"])
        try store.deleteAll(except: entries[2].id)
        #expect(try store.entries(matching: "", limit: 10).map(\.text) == ["entry 2"])
        try store.deleteAll(except: nil)
        #expect(try store.newest() == nil)
    }

    @Test func retentionRoundTripsThroughItsStoredValue() {
        for retention in HistoryRetention.choices {
            #expect(HistoryRetention(storedValue: retention.storedValue) == retention)
        }
        #expect(
            HistoryRetention.choices.map(\.title) == [
                "Keep nothing", "1 day", "7 days", "30 days", "90 days", "Forever",
            ])
        #expect(HistoryRetention(storedValue: "0") == nil)
        #expect(HistoryRetention(storedValue: "soon") == nil)
        #expect(HistoryRetention.choices.contains(.standard))
    }
}

#if canImport(SQLite3)
    import SQLite3

    @Suite struct SQLiteHistoryStoreTests {
        private let database = TemporaryDatabase()

        /// What the "kill during insertion" case rests on: an entry that was added is in the file
        /// without the store being closed, so a second connection (a relaunch) reads it.
        @Test func anAddedEntryIsOnDiskBeforeTheStoreIsClosed() throws {
            let store = try SQLiteHistoryStore(url: database.url)
            let entry = HistoryEntry(createdAt: date(0), text: "written before insertion")
            try store.add(entry)
            let relaunched = try SQLiteHistoryStore(url: database.url)
            #expect(try relaunched.entries(matching: "insertion", limit: 10) == [entry])
            _ = store
        }

        @Test func theFileIsPrivateToTheUser() throws {
            _ = try SQLiteHistoryStore(url: database.url)
            let file = try FileManager.default.attributesOfItem(atPath: database.url.path)
            let directory = try FileManager.default.attributesOfItem(
                atPath: database.url.deletingLastPathComponent().path)
            #expect(file[.posixPermissions] as? Int == 0o600)
            #expect(directory[.posixPermissions] as? Int == 0o700)
        }

        @Test func deleteAllLeavesNoTextInTheFiles() throws {
            let store = try SQLiteHistoryStore(url: database.url)
            try store.add(HistoryEntry(createdAt: date(0), text: "a secret sentence nobody should recover"))
            try store.deleteAll(except: nil)
            let folder = database.url.deletingLastPathComponent()
            for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) {
                let bytes = try Data(contentsOf: folder.appendingPathComponent(name))
                #expect(bytes.range(of: Data("secret sentence".utf8)) == nil, "found in \(name)")
            }
        }

        @Test func deletingOneOrByRuleLeavesNoTextInTheFiles() throws {
            let store = try SQLiteHistoryStore(url: database.url)
            let one = HistoryEntry(createdAt: date(0), text: "first secret sentence")
            try store.add(one)
            try store.add(HistoryEntry(createdAt: date(1), text: "second secret sentence", delivery: .inserted))
            try store.add(HistoryEntry(createdAt: date(2), text: "third secret sentence"))
            try store.add(HistoryEntry(createdAt: date(9), text: "kept"))
            try store.delete(one.id)
            try store.deleteEntries(with: .inserted)
            try store.deleteEntries(createdBefore: date(5))
            #expect(try store.entries(matching: "", limit: 10).map(\.text) == ["kept"])
            let folder = database.url.deletingLastPathComponent()
            for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) {
                let bytes = try Data(contentsOf: folder.appendingPathComponent(name))
                #expect(bytes.range(of: Data("secret sentence".utf8)) == nil, "found in \(name)")
            }
        }

        @Test func refusesADatabaseFromANewerVersion() throws {
            _ = try SQLiteHistoryStore(url: database.url)
            var handle: OpaquePointer?
            sqlite3_open(database.url.path, &handle)
            sqlite3_exec(handle, "PRAGMA user_version = 99", nil, nil, nil)
            sqlite3_close(handle)
            #expect {
                _ = try SQLiteHistoryStore(url: database.url)
            } throws: { error in
                String(describing: error).contains("newer version of Reecho (schema 99)")
            }
        }

        @Test func reportsFilesThatAreNotADatabase() throws {
            try FileManager.default.createDirectory(at: database.directory, withIntermediateDirectories: true)
            let notADatabase = database.directory.appendingPathComponent("plain.txt")
            try Data(repeating: 0x41, count: 4096).write(to: notADatabase)
            #expect(throws: SQLiteHistoryError.self) { _ = try SQLiteHistoryStore(url: notADatabase) }
            // A directory where the file should be cannot be opened at all.
            #expect(throws: SQLiteHistoryError.self) { _ = try SQLiteHistoryStore(url: database.directory) }
        }

        @Test func reportsAFailedStatement() throws {
            let store = try SQLiteHistoryStore(url: database.url)
            let entry = HistoryEntry(createdAt: date(0), text: "once")
            try store.add(entry)
            #expect {
                try store.add(entry)
            } throws: { error in
                (error as? SQLiteHistoryError)?.code == SQLITE_CONSTRAINT
                    && String(describing: error).hasPrefix("History database error 19: ")
            }
            var handle: OpaquePointer?
            sqlite3_open(database.url.path, &handle)
            sqlite3_exec(handle, "DROP TABLE entries", nil, nil, nil)
            sqlite3_close(handle)
            #expect(throws: SQLiteHistoryError.self) { try store.newest() }
            #expect(throws: SQLiteHistoryError.self) { try store.deleteAll(except: nil) }
        }
    }
#endif

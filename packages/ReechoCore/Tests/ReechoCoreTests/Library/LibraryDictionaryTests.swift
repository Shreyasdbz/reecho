// Drives independent Mac replicas through opt-in, offline edits, concurrent writes and reconnects.
#if os(macOS)
    import Foundation
    import Testing

    @testable import ReechoCore

    @Suite struct LibraryDictionaryTests {
        private final class Fixture {
            let directory: URL
            let root: URL
            let id: UUID
            init() throws {
                directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
                root = directory.appending(path: "Shared")
                try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
                id = try LibraryFolderStore.initializeIdentity(at: root)
            }
            deinit { try? FileManager.default.removeItem(at: directory) }
            func replica(_ name: String, _ seed: [DictionaryEntry] = []) throws -> SyncedDictionaryStore {
                try SyncedDictionaryStore(cacheDirectory: directory.appending(path: name), library: id, seed: seed)
            }
        }

        @Test func preservesLocalWordsAndReplicatesOfflineChangesAfterRestart() throws {
            let f = try Fixture()
            let local = try SQLiteDictionaryStore(url: f.directory.appending(path: "local/store.sqlite"))
            let initial = try local.save(
                DictionaryEntry(
                    term: "Riverglass", aliases: ["river glass"], createdAt: Date(timeIntervalSince1970: 1_700_000_000))
            )
            let a = try f.replica("A", local.allEntries())
            let b = try f.replica("B")
            try a.synchronize(in: f.root)
            try b.synchronize(in: f.root)
            #expect(try b.allEntries() == [initial])
            var edit = initial
            edit.replacement = "Riverglass Studio"
            try b.save(edit)
            let reopened = try f.replica("B", [DictionaryEntry(term: "Should never reseed")])
            #expect(try reopened.allEntries() == [edit])
            try reopened.synchronize(in: f.root)
            try a.synchronize(in: f.root)
            #expect(try a.allEntries() == [edit])
            try a.delete(initial.id)
            try a.synchronize(in: f.root)
            try reopened.synchronize(in: f.root)
            #expect(try reopened.allEntries().isEmpty)
            #expect(try local.allEntries() == [initial])
        }

        @Test func simultaneousEditsConvergeAndConcurrentDeleteWins() throws {
            let f = try Fixture()
            let a = try f.replica("A")
            let b = try f.replica("B")
            let c = try f.replica("C")
            let start = try a.save(DictionaryEntry(term: "Junerow"))
            try a.synchronize(in: f.root)
            try b.synchronize(in: f.root)
            var edit = start
            edit.aliases = ["june row"]
            try a.save(edit)
            edit.aliases = ["june roe"]
            try b.save(edit)
            try b.synchronize(in: f.root)
            try a.synchronize(in: f.root)
            try b.synchronize(in: f.root)
            try c.synchronize(in: f.root)
            let agreed = try #require(a.allEntries().first)
            #expect(try b.allEntries() == [agreed] && c.allEntries() == [agreed])
            #expect([["june row"], ["june roe"]].contains(agreed.aliases))

            try a.delete(start.id)
            var stale = agreed
            stale.replacement = "Stale"
            try b.save(stale)
            stale.replacement = "Another offline edit"
            try b.save(stale)
            try b.synchronize(in: f.root)
            try a.synchronize(in: f.root)
            try b.synchronize(in: f.root)
            try c.synchronize(in: f.root)
            #expect(try a.allEntries().isEmpty && b.allEntries().isEmpty && c.allEntries().isEmpty)
            #expect(throws: LibraryDictionaryError.self) { try b.save(stale) }
            try b.save(DictionaryEntry(term: start.term))
            try b.synchronize(in: f.root)
            try a.synchronize(in: f.root)
            #expect(try a.allEntries().map(\.term) == [start.term])
        }

        @Test func independentAddsOfSameSpellingDeduplicateAndDeleteTogether() throws {
            let f = try Fixture()
            let a = try f.replica("A")
            let b = try f.replica("B")
            try a.save(DictionaryEntry(term: "Élan"))
            try b.save(DictionaryEntry(term: "elan", replacement: "Élan Project"))
            try a.synchronize(in: f.root)
            try b.synchronize(in: f.root)
            try a.synchronize(in: f.root)
            let winner = try #require(a.allEntries().first)
            #expect(try a.allEntries().count == 1 && b.allEntries() == [winner])
            #expect(throws: DictionaryError.duplicate("Elan")) { try a.save(DictionaryEntry(term: "Elan")) }
            try a.delete(winner.id)
            try a.synchronize(in: f.root)
            try b.synchronize(in: f.root)
            #expect(try b.allEntries().isEmpty)
        }

        @Test func physicalFolderIdentityAndRevocationPreventPublication() throws {
            let f = try Fixture()
            let a = try f.replica("A")
            let word = try a.save(DictionaryEntry(term: "Starling"))
            let other = f.directory.appending(path: "Another Library")
            try FileManager.default.createDirectory(at: other, withIntermediateDirectories: false)
            try LibraryFolderStore.initializeIdentity(at: other)
            #expect(throws: LibraryFolderError.changedLibrary) { try a.synchronize(in: other) }
            #expect(!FileManager.default.fileExists(atPath: other.appending(path: "Dictionary").path))
            #expect(throws: CancellationError.self) { try a.synchronize(in: f.root, isActive: { false }) }
            #expect(try a.allEntries() == [word])
            #expect(!FileManager.default.fileExists(atPath: f.root.appending(path: "Dictionary").path))
        }

        @Test func badReplicaAndSymlinkLeaveLocalWordsUsable() throws {
            let f = try Fixture()
            let a = try f.replica("A")
            let original = try a.save(DictionaryEntry(term: "Moonvine"))
            try a.synchronize(in: f.root)
            let device = try #require(
                FileManager.default.contentsOfDirectory(
                    at: f.root.appending(path: "Dictionary"), includingPropertiesForKeys: nil
                ).first)
            let content = try Data(contentsOf: device)
            try Data("not a dictionary".utf8).write(to: device)
            #expect(throws: (any Error).self) { try a.synchronize(in: f.root) }
            #expect(try a.allEntries() == [original])
            try content.write(to: device)
            try a.synchronize(in: f.root)
            try FileManager.default.removeItem(at: device)
            let unrelated = f.directory.appending(path: "elsewhere.json")
            try content.write(to: unrelated)
            try FileManager.default.createSymbolicLink(at: device, withDestinationURL: unrelated)
            #expect(throws: LibraryDictionaryError.self) { try a.synchronize(in: f.root) }
            #expect(try Data(contentsOf: unrelated) == content)
        }

        @Test func concurrentAdditionsAndRenameSurviveRepeatedSync() throws {
            let f = try Fixture()
            let a = try f.replica("A")
            let b = try f.replica("B")
            var first = try a.save(DictionaryEntry(term: "Amberline"))
            try b.save(DictionaryEntry(term: "Bluewing"))
            try a.synchronize(in: f.root)
            try b.synchronize(in: f.root)
            try a.synchronize(in: f.root)
            first.term = "Sunbeam"
            try a.save(first)
            try a.synchronize(in: f.root)
            try b.synchronize(in: f.root)
            #expect(try b.allEntries().map(\.term) == ["Bluewing", "Sunbeam"])
            try b.deleteAll()
            try b.synchronize(in: f.root)
            try a.synchronize(in: f.root)
            #expect(try a.allEntries().isEmpty)
        }
    }
#endif

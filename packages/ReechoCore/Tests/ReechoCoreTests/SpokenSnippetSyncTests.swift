// Verifies independent replicas against the same Finder-style transport.

#if os(macOS)
    import Foundation
    import Testing

    @testable import ReechoCore

    @Suite struct SpokenSnippetSyncTests {
        private let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        private var aURL: URL { root.appending(path: "Mac A/snippets.json") }
        private var bURL: URL { root.appending(path: "Mac B/snippets.json") }
        private var shared: URL { root.appending(path: "Shared") }

        private func transport() throws -> FileSnippetSyncTransport {
            try FileManager.default.createDirectory(at: shared, withIntermediateDirectories: true)
            return try FileSnippetSyncTransport.create(shared)
        }

        @Test func joiningWaitsForTheFirstMacsMarkerAndThenExchangesSnippets() throws {
            defer { try? FileManager.default.removeItem(at: root) }
            let creator = try transport()
            let pendingFolder = root.appending(path: "Pending")
            try FileManager.default.createDirectory(at: pendingFolder, withIntermediateDirectories: true)
            let a = SpokenSnippetStore(url: aURL)
            let b = SpokenSnippetStore(url: bURL)
            let first = SpokenSnippet(name: "First", text: "First text")
            let second = SpokenSnippet(name: "Second", text: "Second text")
            try a.enableSync(destination: creator.destination)
            try a.upsert(first)
            try a.synchronize(using: creator)
            try b.upsert(second)
            for _ in 0..<2 {
                #expect(throws: FileSnippetSyncTransport.SetupError.waitingForMarker) {
                    try FileSnippetSyncTransport.join(pendingFolder)
                }
            }
            #expect(try FileManager.default.contentsOfDirectory(atPath: pendingFolder.path).isEmpty)
            #expect(try b.syncDestination() == nil)
            #expect(try b.entries() == [second])
            for file in try FileManager.default.contentsOfDirectory(at: shared, includingPropertiesForKeys: nil) {
                try FileManager.default.copyItem(at: file, to: pendingFolder.appending(path: file.lastPathComponent))
            }
            #expect(throws: FileSnippetSyncTransport.SetupError.alreadyCreated) {
                try FileSnippetSyncTransport.create(pendingFolder)
            }
            let joiner = try FileSnippetSyncTransport.join(pendingFolder)
            #expect(joiner.destination == creator.destination)
            try b.enableSync(destination: joiner.destination)
            try b.synchronize(using: joiner)
            #expect(try b.entries() == [first, second])
            for file in try FileManager.default.contentsOfDirectory(at: pendingFolder, includingPropertiesForKeys: nil)
            {
                let copy = shared.appending(path: file.lastPathComponent)
                if !FileManager.default.fileExists(atPath: copy.path) {
                    try FileManager.default.copyItem(at: file, to: copy)
                }
            }
            try a.synchronize(using: creator)
            #expect(try a.entries() == [first, second])
        }

        @Test func migratesExistingIDsAndExactTextWithoutRewritingTheLegacyFile() throws {
            defer { try? FileManager.default.removeItem(at: root) }
            let a = SpokenSnippetStore(url: aURL)
            let snippet = SpokenSnippet(name: "Email signature", text: "  Best,\nSam ☕️\n")
            try a.save([snippet])
            let legacy = try Data(contentsOf: aURL)
            let pointer = try transport()
            let b = SpokenSnippetStore(url: bURL)
            #expect(try a.syncDestination() == nil)
            #expect(try !a.synchronize(using: pointer))
            #expect(try pointer.snapshots().isEmpty)
            try a.enableSync(destination: pointer.destination)
            try a.synchronize(using: pointer)
            try b.enableSync(destination: pointer.destination)
            try b.synchronize(using: pointer)
            #expect(try b.entries() == [snippet])
            #expect(try Data(contentsOf: aURL) == legacy)
            #expect(try SpokenSnippetStore(url: aURL).syncDestination() == pointer.destination)
        }

        @Test func mergesIndependentEditsAndDeletionWinsAgainstAnOfflineEdit() throws {
            defer { try? FileManager.default.removeItem(at: root) }
            let pointer = try transport()
            let a = SpokenSnippetStore(url: aURL)
            let b = SpokenSnippetStore(url: bURL)
            try a.enableSync(destination: pointer.destination)
            try b.enableSync(destination: pointer.destination)
            let first = SpokenSnippet(name: "First", text: "First text")
            let second = SpokenSnippet(name: "Second", text: "Second text")
            try a.upsert(first)
            try b.upsert(second)
            try a.synchronize(using: pointer)
            try b.synchronize(using: pointer)
            try a.synchronize(using: pointer)
            #expect(try a.entries() == [first, second])
            #expect(try b.entries() == [first, second])
            try a.delete(first.id)
            try b.upsert(SpokenSnippet(id: first.id, name: first.name, text: "Offline edit"))
            try a.synchronize(using: pointer)
            try b.synchronize(using: pointer)
            try a.synchronize(using: pointer)
            #expect(try a.entries() == [second])
            #expect(try b.entries() == [second])
            #expect(throws: SnippetSyncError.retiredSnippet) { try b.upsert(first) }
            let addedAgain = SpokenSnippet(name: first.name, text: "New ID")
            try a.upsert(addedAgain)
            try a.synchronize(using: pointer)
            try b.synchronize(using: pointer)
            #expect(try b.entries() == [addedAgain, second])
        }

        @Test func concurrentEditsConvergeAndRecordTheAlternateButSequentialEditsDoNotConflict() throws {
            defer { try? FileManager.default.removeItem(at: root) }
            let pointer = try transport()
            let a = SpokenSnippetStore(url: aURL)
            let b = SpokenSnippetStore(url: bURL)
            try a.enableSync(destination: pointer.destination)
            try b.enableSync(destination: pointer.destination)
            let seed = SpokenSnippet(name: "Lunch", text: "Soup")
            try a.upsert(seed)
            try a.synchronize(using: pointer)
            try b.synchronize(using: pointer)
            let aEdit = SpokenSnippet(id: seed.id, name: seed.name, text: "Toast")
            let bEdit = SpokenSnippet(id: seed.id, name: seed.name, text: "Salad")
            try a.upsert(aEdit)
            try b.upsert(bEdit)
            try a.synchronize(using: pointer)
            try b.synchronize(using: pointer)
            try a.synchronize(using: pointer)
            let winner = try #require(a.entries().first)
            #expect(try b.entries() == [winner])
            #expect(try a.syncConflicts() == [winner == aEdit ? bEdit : aEdit])
            #expect(try b.syncConflicts() == a.syncConflicts())
            let resolved = SpokenSnippet(id: seed.id, name: seed.name, text: "Noodles")
            try b.upsert(resolved)
            try b.synchronize(using: pointer)
            try a.synchronize(using: pointer)
            #expect(try a.entries() == [resolved])
            #expect(try a.syncConflicts().isEmpty)
        }

        @Test func sameNameCollisionKeepsOneCommandAndDeleteRetiresBothKnownIDs() throws {
            defer { try? FileManager.default.removeItem(at: root) }
            let pointer = try transport()
            let a = SpokenSnippetStore(url: aURL)
            let b = SpokenSnippetStore(url: bURL)
            try a.enableSync(destination: pointer.destination)
            try b.enableSync(destination: pointer.destination)
            let original = SpokenSnippet(name: "Book club", text: "Bring a question.")
            let duplicate = SpokenSnippet(name: "Book Club", text: "Bring a book.")
            try a.upsert(original)
            try b.upsert(duplicate)
            try a.synchronize(using: pointer)
            try b.synchronize(using: pointer)
            try a.synchronize(using: pointer)
            let winner = try #require(b.entries().first)
            #expect(try a.entries() == [winner])
            #expect(try a.syncConflicts() == [winner == original ? duplicate : original])
            try b.delete(winner.id)
            try b.synchronize(using: pointer)
            try a.synchronize(using: pointer)
            #expect(try a.entries().isEmpty)
            #expect(try b.entries().isEmpty)
        }

        @Test func staleOpenDraftCannotOverwriteAnImportedEdit() throws {
            defer { try? FileManager.default.removeItem(at: root) }
            let pointer = try transport()
            let a = SpokenSnippetStore(url: aURL)
            let b = SpokenSnippetStore(url: bURL)
            try a.enableSync(destination: pointer.destination)
            try b.enableSync(destination: pointer.destination)
            let seed = SpokenSnippet(name: "Lunch", text: "Soup")
            try a.upsert(seed)
            try a.synchronize(using: pointer)
            try b.synchronize(using: pointer)
            let original = try #require(a.entries().first)
            let peer = SpokenSnippet(id: seed.id, name: seed.name, text: "Salad")
            try b.upsert(peer)
            try b.synchronize(using: pointer)
            try a.synchronize(using: pointer)
            let draft = SpokenSnippet(id: seed.id, name: seed.name, text: "Toast")
            #expect(throws: SnippetSyncError.staleDraft) { try a.upsert(draft, replacing: original) }
            #expect(try a.entries() == [peer])
            try a.upsert(draft, replacing: peer)
            #expect(try a.entries() == [draft])
        }

        @Test func renamingANameCollisionRevealsTheOtherSnippet() throws {
            defer { try? FileManager.default.removeItem(at: root) }
            let pointer = try transport()
            let a = SpokenSnippetStore(url: aURL)
            let b = SpokenSnippetStore(url: bURL)
            try a.enableSync(destination: pointer.destination)
            try b.enableSync(destination: pointer.destination)
            let first = SpokenSnippet(name: "Book club", text: "Bring a book.")
            let second = SpokenSnippet(name: "Book Club", text: "Bring questions.")
            try a.upsert(first)
            try b.upsert(second)
            try a.synchronize(using: pointer)
            try b.synchronize(using: pointer)
            try a.synchronize(using: pointer)
            let winner = try #require(a.entries().first)
            let other = winner == first ? second : first
            let renamed = SpokenSnippet(id: winner.id, name: "Reading group", text: winner.text)
            try a.upsert(renamed)
            try a.synchronize(using: pointer)
            try b.synchronize(using: pointer)
            #expect(try a.entries() == [other, renamed])
            #expect(try b.entries() == [other, renamed])
            #expect(try a.syncConflicts().isEmpty)
        }

        @Test func openDraftCanRenameItsUnchangedSnippetAfterSyncHidesIt() throws {
            defer { try? FileManager.default.removeItem(at: root) }
            let pointer = try transport()
            let a = SpokenSnippetStore(url: aURL)
            let b = SpokenSnippetStore(url: bURL)
            try a.enableSync(destination: pointer.destination)
            try b.enableSync(destination: pointer.destination)
            let original = SpokenSnippet(name: "Book club", text: "Bring a book.")
            try a.upsert(original)
            let displayed = try #require(a.entries().first)
            var peer = SpokenSnippet(name: "Book Club", text: "Bring questions.")
            try b.upsert(peer)
            peer.text = "Bring two questions."
            try b.upsert(peer)
            try b.synchronize(using: pointer)
            try a.synchronize(using: pointer)
            #expect(try a.entries() == [peer])
            #expect(try a.syncConflicts() == [original])
            let renamed = SpokenSnippet(id: original.id, name: "Reading group", text: original.text)
            try a.upsert(renamed, replacing: displayed)
            try a.synchronize(using: pointer)
            try b.synchronize(using: pointer)
            #expect(try a.entries() == [peer, renamed])
            #expect(try b.entries() == [peer, renamed])
            #expect(try a.syncConflicts().isEmpty)
        }

        @Test func deletionWhileOptedOutSurvivesSwitchingFoldersAndReturning() throws {
            defer { try? FileManager.default.removeItem(at: root) }
            let original = try transport()
            let secondFolder = root.appending(path: "Other")
            try FileManager.default.createDirectory(at: secondFolder, withIntermediateDirectories: true)
            let second = try FileSnippetSyncTransport.create(secondFolder)
            let a = SpokenSnippetStore(url: aURL)
            let b = SpokenSnippetStore(url: bURL)
            try a.enableSync(destination: original.destination)
            try b.enableSync(destination: original.destination)
            let snippet = SpokenSnippet(name: "Lunch", text: "Soup")
            try b.upsert(snippet)
            try b.synchronize(using: original)
            try a.synchronize(using: original)
            try a.disableSync()
            try a.delete(snippet.id)
            try a.enableSync(destination: second.destination)
            try a.synchronize(using: second)
            #expect(try second.snapshots().isEmpty)
            try a.disableSync()
            try a.enableSync(destination: original.destination)
            try a.synchronize(using: original)
            try b.synchronize(using: original)
            #expect(try a.entries().isEmpty)
            #expect(try b.entries().isEmpty)
        }

        @Test func optOutKeepsMergedSnippetsAndStopsReadsAndWritesUntilExplicitReenable() throws {
            defer { try? FileManager.default.removeItem(at: root) }
            let pointer = try transport()
            let a = SpokenSnippetStore(url: aURL)
            let b = SpokenSnippetStore(url: bURL)
            try a.enableSync(destination: pointer.destination)
            try b.enableSync(destination: pointer.destination)
            let first = SpokenSnippet(name: "Opening line", text: "Welcome.")
            try b.upsert(first)
            try b.synchronize(using: pointer)
            try a.synchronize(using: pointer)
            try a.disableSync()
            let reopened = SpokenSnippetStore(url: aURL)
            let local = SpokenSnippet(name: "Local line", text: "Keep this here until I turn sync on.")
            try reopened.upsert(local)
            try b.delete(first.id)
            try b.synchronize(using: pointer)
            let before = try pointer.snapshots()
            #expect(try !reopened.synchronize(using: pointer))
            #expect(try pointer.snapshots() == before)
            #expect(try reopened.entries() == [local, first])
            try reopened.enableSync(destination: pointer.destination)
            try reopened.synchronize(using: pointer)
            try b.synchronize(using: pointer)
            #expect(try reopened.entries() == [local])
            #expect(try b.entries() == [local])
        }

        @Test func corruptDocumentsAndReplacedFoldersDoNotEraseLocalSnippets() throws {
            defer { try? FileManager.default.removeItem(at: root) }
            let first = SpokenSnippet(name: "Local", text: "Keep me.")
            let a = SpokenSnippetStore(url: aURL)
            let pointer = try transport()
            try a.enableSync(destination: pointer.destination)
            try a.upsert(first)
            try Data("invalid".utf8).write(to: shared.appending(path: "reecho-snippets-\(UUID().uuidString).json"))
            #expect(throws: (any Error).self) { try a.synchronize(using: pointer) }
            #expect(try a.entries() == [first])
            try FileManager.default.removeItem(at: shared)
            let replacement = try transport()
            #expect(pointer.destination != replacement.destination)
            #expect(throws: SnippetSyncError.changedFolder) { try a.synchronize(using: pointer) }
            #expect(try a.entries() == [first])
        }
    }
#endif

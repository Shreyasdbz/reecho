// Exercises a real iCloud Drive provider with temporary, invented documents on an opted-in Mac.
#if os(macOS)
    import Foundation
    import Testing

    @testable import ReechoCore

    @Suite struct LibraryDriveIntegrationTests {
        @Test(.enabled(if: ProcessInfo.processInfo.environment["REECHO_TEST_ICLOUD_PARENT"] != nil))
        func uploadsInventedMemoToDriveAndReopensFromAnIndependentSelection() async throws {
            let path = try #require(ProcessInfo.processInfo.environment["REECHO_TEST_ICLOUD_PARENT"])
            let parent = URL(fileURLWithPath: path, isDirectory: true)
            let files = FileManager.default
            try #require(files.isUbiquitousItem(at: parent))
            let run = UUID().uuidString
            let scratch = parent.appending(path: "Reecho provider test \(run)", directoryHint: .isDirectory)
            try files.createDirectory(at: scratch, withIntermediateDirectories: false)
            defer { try? files.removeItem(at: scratch) }
            let firstSuite = "reecho-icloud-writer-\(run)"
            let secondSuite = "reecho-icloud-reader-\(run)"
            let a = try #require(UserDefaults(suiteName: firstSuite))
            let b = try #require(UserDefaults(suiteName: secondSuite))
            defer {
                a.removePersistentDomain(forName: firstSuite)
                b.removePersistentDomain(forName: secondSuite)
            }
            let local = files.temporaryDirectory.appending(path: run)
            defer { try? files.removeItem(at: local) }
            let writer = LibraryFolderStore(localRoot: local, defaults: a)
            let folder = try writer.select(.iCloud, in: scratch)
            let target = folder.root.appending(path: "test-transcript.txt")
            let content = Data("The green bicycle waits at the station.".utf8)
            try LibraryFileAccess.write(at: target) { try content.write(to: $0, options: .atomic) }
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .seconds(90))
            while true {
                var probe = target
                probe.removeAllCachedResourceValues()
                let values = try probe.resourceValues(forKeys: [
                    .ubiquitousItemIsUploadedKey, .ubiquitousItemUploadingErrorKey,
                ])
                if let error = values.ubiquitousItemUploadingError { throw error }
                if values.ubiquitousItemIsUploaded == true { break }
                try #require(clock.now < deadline, "iCloud Drive did not acknowledge the test file upload")
                try await Task.sleep(for: .seconds(1))
            }
            let reader = LibraryFolderStore(localRoot: local, defaults: b)
            _ = try reader.select(.iCloud, in: folder.root)
            let retrieved = try reader.resolve().root.appending(path: "test-transcript.txt")
            #expect(try LibraryFileAccess.read(at: retrieved) { try Data(contentsOf: $0) } == content)

            // Re-read the invented file after asking the actual provider to evict its local bytes.
            try files.evictUbiquitousItem(at: target)
            let restoreDeadline = clock.now.advanced(by: .seconds(60))
            var evicted = retrieved
            evicted.removeAllCachedResourceValues()
            try #require(
                try evicted.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
                    .ubiquitousItemDownloadingStatus == .notDownloaded)
            var requestedDownload = false
            var restored: Data?
            while restored == nil {
                do {
                    restored = try LibraryFileAccess.read(at: retrieved) { try Data(contentsOf: $0) }
                } catch LibraryFolderError.waitingForDownload {
                    requestedDownload = true
                    try #require(clock.now < restoreDeadline)
                    try await Task.sleep(for: .seconds(1))
                }
            }
            #expect(requestedDownload && restored == content)

            let alpha = try SyncedDictionaryStore(
                cacheDirectory: local.appending(path: "A"), library: folder.id, seed: [])
            let beta = try SyncedDictionaryStore(
                cacheDirectory: local.appending(path: "B"), library: folder.id, seed: [])
            let word = try alpha.save(DictionaryEntry(term: "Fablewheel"))
            try alpha.synchronize(in: folder.root)
            try beta.synchronize(in: folder.root)
            #expect(try beta.allEntries() == [word])
            try beta.delete(word.id)
            try beta.synchronize(in: folder.root)
            try alpha.synchronize(in: folder.root)
            #expect(try alpha.allEntries().isEmpty)
        }
    }
#endif

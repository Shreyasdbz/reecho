// Verifies library switches, Finder moves, provider delays and coordinated recovery on disposable files.
#if os(macOS)
    import Foundation
    import Testing

    @testable import ReechoCore

    @Suite struct LibraryFolderTests {
        private final class Fixture {
            let directory: URL
            let local: URL
            let external: URL
            let defaults: UserDefaults
            let suite = "reecho-test-\(UUID().uuidString)"

            init() throws {
                directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
                local = directory.appending(path: "private/Library", directoryHint: .isDirectory)
                external = directory.appending(path: "External", directoryHint: .isDirectory)
                defaults = try #require(UserDefaults(suiteName: suite))
                try FileManager.default.createDirectory(at: external, withIntermediateDirectories: true)
            }

            deinit {
                defaults.removePersistentDomain(forName: suite)
                try? FileManager.default.removeItem(at: directory)
            }

            func store(cloud: Bool = false) -> LibraryFolderStore {
                LibraryFolderStore(localRoot: local, defaults: defaults, isCloudFolder: { _ in cloud })
            }
        }

        @Test func switchAndReopenKeepEachLibraryIntact() throws {
            let fixture = try Fixture()
            let store = fixture.store()
            let original = try store.resolve()
            #expect(original.kind == .local)
            let localFile = original.root.appending(path: "existing")
            try Data("local only".utf8).write(to: localFile)
            let external = try store.select(.custom, in: fixture.external)
            #expect(external.kind == .custom)
            #expect(!FileManager.default.fileExists(atPath: external.root.appending(path: "existing").path))
            let remoteFile = external.root.appending(path: "separate")
            try Data("another memo".utf8).write(to: remoteFile)
            #expect(
                try fixture.store().resolve().root.standardizedFileURL.path == external.root.standardizedFileURL.path)
            #expect(try store.select(.local) == original)
            #expect(try fixture.store().resolve() == original)
            #expect(try Data(contentsOf: remoteFile) == Data("another memo".utf8))
            #expect(try Data(contentsOf: localFile) == Data("local only".utf8))
        }

        @Test func iCloudOpensReechoAndNeverNestsIt() throws {
            let fixture = try Fixture()
            let store = fixture.store(cloud: true)
            let opened = try store.select(.iCloud, in: fixture.external)
            #expect(opened.root.lastPathComponent == "Reecho")
            #expect(opened.root.deletingLastPathComponent().path == fixture.external.resolvingSymlinksInPath().path)
            #expect(try store.select(.iCloud, in: opened.root) == opened)
            #expect(try store.resolve().kind == .iCloud)
            #expect(throws: LibraryFolderError.needsICloudFolder) { try fixture.store(cloud: false).resolve() }
            #expect(try fixture.store(cloud: true).resolve().kind == .iCloud)
        }

        @Test func failedSwitchDoesNotChangeSelectionOrCreateCloudFolder() throws {
            let fixture = try Fixture()
            let store = fixture.store()
            let previous = try store.select(.custom, in: fixture.external)
            #expect(throws: LibraryFolderError.needsICloudFolder) { try store.select(.iCloud, in: fixture.external) }
            #expect(!FileManager.default.fileExists(atPath: fixture.external.appending(path: "Reecho").path))
            #expect(throws: LibraryFolderError.unavailable) {
                try store.select(.custom, in: fixture.directory.appending(path: "missing"))
            }
            let reopened = try store.resolve().root.standardizedFileURL.resolvingSymlinksInPath().path
            #expect(reopened == previous.root.standardizedFileURL.resolvingSymlinksInPath().path)
        }

        @Test func externalBookmarkFollowsRenameAndMissingVolumeStaysMissing() throws {
            let fixture = try Fixture()
            let store = fixture.store()
            _ = try store.select(.custom, in: fixture.external)
            let renamed = fixture.directory.appending(path: "Renamed", directoryHint: .isDirectory)
            try FileManager.default.moveItem(at: fixture.external, to: renamed)
            let reopened = try store.resolve().root.standardizedFileURL.resolvingSymlinksInPath().path
            #expect(reopened == renamed.standardizedFileURL.resolvingSymlinksInPath().path)
            try FileManager.default.removeItem(at: renamed)
            #expect(throws: LibraryFolderError.unavailable) { try store.resolve() }
            #expect(!FileManager.default.fileExists(atPath: fixture.local.path))
            #expect(!FileManager.default.fileExists(atPath: renamed.path))
        }

        @Test func changedIdentityCannotSilentlyRedirectWrites() throws {
            let fixture = try Fixture()
            let store = fixture.store()
            _ = try store.select(.custom, in: fixture.external)
            let marker = fixture.external.appending(path: "Reecho Library.json")
            let original = try Data(contentsOf: marker)
            try JSONEncoder().encode(UUID()).write(to: marker, options: .atomic)
            #expect(throws: LibraryFolderError.changedLibrary) { try store.resolve() }
            try original.write(to: marker, options: .atomic)
            #expect(try store.resolve().kind == .custom)
            try Data("Some other document".utf8).write(to: marker)
            #expect(throws: LibraryFolderError.changedLibrary) { try store.select(.custom, in: fixture.external) }
            #expect(try Data(contentsOf: marker) == Data("Some other document".utf8))
        }

        @Test func rejectsSymlinkedCloudLibrary() throws {
            let fixture = try Fixture()
            let store = fixture.store(cloud: true)
            let link = fixture.external.appending(path: "Reecho")
            let other = fixture.directory.appending(path: "Unrelated")
            try FileManager.default.createDirectory(at: other, withIntermediateDirectories: false)
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: other)
            #expect(throws: LibraryFolderError.unavailable) { try store.select(.iCloud, in: fixture.external) }
            #expect(try FileManager.default.contentsOfDirectory(atPath: other.path).isEmpty)
        }

        @Test func damagedPreferenceRequiresExplicitSelection() throws {
            let fixture = try Fixture()
            let store = fixture.store()
            fixture.defaults.set("damaged", forKey: "studio.library.selection.v1")
            #expect(throws: LibraryFolderError.unreadableSelection) { try store.resolve() }
            #expect(!FileManager.default.fileExists(atPath: fixture.local.path))
            #expect(try store.select(.local).kind == .local)
        }

        @Test func waitingFilesDownloadAndConflictsStayUntouched() throws {
            var downloads = 0
            for status in [URLUbiquitousItemDownloadingStatus.notDownloaded, .downloaded] {
                #expect(throws: LibraryFolderError.waitingForDownload) {
                    try LibraryFileAccess.ensureResident(status: status, conflict: false) { downloads += 1 }
                }
            }
            #expect(throws: LibraryFolderError.unresolvedConflict) {
                try LibraryFileAccess.ensureResident(status: .notDownloaded, conflict: true) { downloads += 1 }
            }
            for status in [nil, URLUbiquitousItemDownloadingStatus.current] {
                try LibraryFileAccess.ensureResident(status: status, conflict: false) { downloads += 1 }
            }
            #expect(downloads == 2)
        }

        @Test func coordinatedCreateReadAndDeletePropagateErrors() throws {
            let fixture = try Fixture()
            let file = fixture.external.appending(path: "transcript.txt")
            let data = Data("Invented memo.".utf8)
            try LibraryFileAccess.write(at: file) { try data.write(to: $0, options: .atomic) }
            #expect(try LibraryFileAccess.read(at: file) { try Data(contentsOf: $0) } == data)
            #expect(throws: LibraryFolderError.changedLibrary) {
                try LibraryFileAccess.write(at: file) { _ in throw LibraryFolderError.changedLibrary }
            }
            try LibraryFileAccess.write(at: file, options: .forDeleting) { try FileManager.default.removeItem(at: $0) }
            #expect(throws: (any Error).self) { try LibraryFileAccess.read(at: file) { try Data(contentsOf: $0) } }
        }
    }
#endif

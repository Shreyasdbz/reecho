// Verifies library switches, Finder moves, provider delays and coordinated recovery on disposable files.
#if os(macOS)
    import Darwin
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

        @Test func protectsTheDefaultLibraryOnLaunchWithoutChangingSelectedLibraryPermissions() throws {
            let fixture = try Fixture()
            let store = fixture.store()
            let original = try store.resolve()
            let files = FileManager.default
            let marker = original.root.appending(path: "Reecho Library.json")
            func mode(_ url: URL) throws -> Int? {
                try files.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
            }
            #expect(try mode(original.root) == 0o700)
            #expect(try mode(marker) == 0o600)
            let memos = original.root.appending(path: "Memos")
            try files.createDirectory(
                at: memos, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o755])
            let transcript = memos.appending(path: "transcript.txt")
            try Data("Recovered".utf8).write(to: transcript)
            try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: original.root.path)
            try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: transcript.path)
            _ = try store.select(.custom, in: fixture.external)
            let shared = fixture.external.appending(path: "shared.txt")
            try Data().write(to: shared)
            try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: shared.path)
            try files.createSymbolicLink(at: memos.appending(path: "link"), withDestinationURL: shared)
            try files.linkItem(at: shared, to: memos.appending(path: "hardlink"))

            #expect(try fixture.store().resolve().kind == .custom)
            #expect(try mode(original.root) == 0o700)
            #expect(try mode(memos) == 0o700)
            #expect(try mode(transcript) == 0o600)
            #expect(try mode(shared) == 0o644)
            #expect(try String(contentsOf: transcript, encoding: .utf8) == "Recovered")
        }

        @Test func selectionOfAnAncestorDoesNotSkipDefaultLibraryMigration() throws {
            let fixture = try Fixture()
            let store = fixture.store()
            let local = try store.resolve().root
            let parent = local.deletingLastPathComponent()
            let files = FileManager.default
            func mode(_ url: URL) throws -> Int? {
                try files.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
            }
            try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: local.path)
            try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: parent.path)
            let selected = try store.select(.custom, in: parent)
            let marker = parent.appending(path: "Reecho Library.json")
            try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: marker.path)
            #expect(try store.resolve() == selected)
            #expect(try mode(local) == 0o700)
            #expect(try mode(parent) == 0o755)
            #expect(try mode(marker) == 0o644)
        }

        @Test(arguments: [LibraryFolderKind.custom, .iCloud])
        func unreadableItemDoesNotStopMigrationOrBlockLibraryResolution(_ kind: LibraryFolderKind) throws {
            let fixture = try Fixture()
            let store = fixture.store(cloud: true)
            let local = try store.resolve()
            let files = FileManager.default
            let unreadable = local.root.appending(path: "unreadable")
            let readable = local.root.appending(path: "readable")
            try Data().write(to: unreadable)
            try Data().write(to: readable)
            try files.setAttributes([.posixPermissions: 0o000], ofItemAtPath: unreadable.path)
            try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: readable.path)
            try #require(!files.isReadableFile(atPath: unreadable.path))
            let selected = try store.select(kind, in: fixture.external)
            #expect(try store.resolve() == selected)
            #expect(try files.attributesOfItem(atPath: readable.path)[.posixPermissions] as? Int == 0o600)
            #expect(try store.select(.local) == local)
            #expect(try store.resolve() == local)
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

        @Test func returningToDefaultKeepsPreviouslySelectedNestedLibrariesUntouched() throws {
            let fixture = try Fixture()
            let store = fixture.store()
            let local = try store.resolve()
            let files = FileManager.default
            func mode(_ url: URL) throws -> Int? {
                try files.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
            }
            for name in ["First", "Second"] {
                let folder = local.root.appending(path: name)
                try files.createDirectory(
                    at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o755])
                _ = try store.select(.custom, in: folder)
                let marker = folder.appending(path: "Reecho Library.json")
                try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: marker.path)
            }
            let moved = local.root.appending(path: "Renamed")
            try files.moveItem(at: local.root.appending(path: "First"), to: moved)
            let localFile = local.root.appending(path: "Default.txt")
            try Data().write(to: localFile)
            try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: localFile.path)
            #expect(try store.select(.local) == local)
            #expect(try fixture.store().resolve() == local)
            #expect(try mode(localFile) == 0o600)
            for folder in [moved, local.root.appending(path: "Second")] {
                #expect(try mode(folder) == 0o755)
                #expect(try mode(folder.appending(path: "Reecho Library.json")) == 0o644)
            }
        }

        @Test func switchingToDefaultRemembersAnExistingNestedSelection() throws {
            let fixture = try Fixture()
            let store = fixture.store()
            let local = try store.resolve()
            let nested = local.root.appending(path: "Nested")
            let files = FileManager.default
            try files.createDirectory(
                at: nested, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o755])
            _ = try store.select(.custom, in: nested)
            fixture.defaults.removeObject(forKey: "studio.library.nestedSelections.v1")
            #expect(try fixture.store().select(.local) == local)
            #expect(try fixture.store().resolve() == local)
            #expect(try files.attributesOfItem(atPath: nested.path)[.posixPermissions] as? Int == 0o755)
        }

        @Test func migrationRemovesExtendedAccessGrantsFromFilesAndDirectories() throws {
            let fixture = try Fixture()
            let store = fixture.store()
            let original = try store.resolve()
            let marker = original.root.appending(path: "Reecho Library.json")
            func hasACLEntries(_ url: URL) -> Bool {
                guard let acl = acl_get_file(url.path, ACL_TYPE_EXTENDED) else { return false }
                defer { acl_free(UnsafeMutableRawPointer(acl)) }
                var entry: acl_entry_t?
                return acl_get_entry(acl, Int32(ACL_FIRST_ENTRY.rawValue), &entry) == 0
            }
            for url in [original.root, marker] {
                let chmod = Process()
                chmod.executableURL = URL(fileURLWithPath: "/bin/chmod")
                chmod.arguments = ["+a", "everyone allow readattr", url.path]
                try chmod.run()
                chmod.waitUntilExit()
                try #require(chmod.terminationStatus == 0)
                try #require(hasACLEntries(url))
            }
            _ = try store.resolve()
            #expect(!hasACLEntries(original.root))
            #expect(!hasACLEntries(marker))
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

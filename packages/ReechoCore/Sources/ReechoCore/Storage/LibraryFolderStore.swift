// Remembers the selected Studio library by bookmark and verifies its identity before use.
#if os(macOS)
    import Foundation

    /// Where the user chose to keep Studio documents. The choice applies only to this Mac.
    public enum LibraryFolderKind: String, Codable, Sendable {
        case local, iCloud, custom
    }

    /// An opened Studio library, verified against its saved identity.
    public struct LibraryFolder: Equatable, Sendable {
        public let root: URL
        public let kind: LibraryFolderKind
        public let id: UUID
    }

    /// Resolves the local default or a user-selected directory. Switching changes the active library only.
    public struct LibraryFolderStore {
        private struct Selection: Codable {
            let kind: LibraryFolderKind
            let bookmark: Data
            let id: UUID
        }
        private static let preference = "studio.library.selection.v1"
        private static let nestedPreference = "studio.library.nestedSelections.v1"
        private static let markerName = "Reecho Library.json"
        private let localRoot: URL
        private let defaults: UserDefaults
        private let isCloudFolder: (URL) -> Bool

        /// Use a private preference suite and temporary local root for tests.
        public init(
            localRoot: URL, defaults: UserDefaults = .standard,
            isCloudFolder: @escaping (URL) -> Bool = { FileManager.default.isUbiquitousItem(at: $0) }
        ) {
            self.localRoot = localRoot
            self.defaults = defaults
            self.isCloudFolder = isCloudFolder
        }

        /// The intended external library, even when its volume is disconnected.
        public static func selectedExternalID(in defaults: UserDefaults) -> UUID? {
            guard let data = defaults.data(forKey: preference) else { return nil }
            return (try? JSONDecoder().decode(Selection.self, from: data))?.id
        }

        /// The original preference survives unavailable volumes, cloud placeholders and failed switches.
        public func resolve() throws -> LibraryFolder {
            guard defaults.object(forKey: Self.preference) != nil else {
                return try openLocal()
            }
            guard let data = defaults.data(forKey: Self.preference),
                let saved = try? JSONDecoder().decode(Selection.self, from: data)
            else { throw LibraryFolderError.unreadableSelection }
            var stale = false
            let url: URL
            do {
                url = try resolveBookmark(saved.bookmark, stale: &stale)
            } catch {
                protectExistingLocal()
                throw LibraryFolderError.unavailable
            }
            protectExistingLocal(excluding: url.resolvingSymlinksInPath())
            try checkFolder(url)
            if saved.kind == .iCloud, !isCloudFolder(url) { throw LibraryFolderError.needsICloudFolder }
            guard try Self.identifier(at: url) == saved.id else { throw LibraryFolderError.changedLibrary }
            if stale { try persist(saved.kind, root: url, id: saved.id) }
            return LibraryFolder(
                root: url.standardizedFileURL.resolvingSymlinksInPath(), kind: saved.kind, id: saved.id)
        }

        /// Opens or creates Reecho inside the selected iCloud folder. A custom folder is used as selected.
        @discardableResult
        public func select(_ kind: LibraryFolderKind, in selected: URL? = nil) throws -> LibraryFolder {
            rememberActiveNestedLibrary()
            if kind == .local {
                let library = try openLocal()
                defaults.removeObject(forKey: Self.preference)
                return library
            }
            guard let selected else { throw LibraryFolderError.unavailable }
            let folder = selected.standardizedFileURL.resolvingSymlinksInPath()
            try checkFolder(folder)
            var root = folder
            if kind == .iCloud {
                guard isCloudFolder(folder) else { throw LibraryFolderError.needsICloudFolder }
                if folder.lastPathComponent != "Reecho" {
                    root = folder.appending(path: "Reecho", directoryHint: .isDirectory)
                    try LibraryFileAccess.write(at: root) { target in
                        if !FileManager.default.fileExists(atPath: target.path) {
                            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
                        }
                    }
                }
            }
            try checkFolder(root)
            let id = try Self.initializeIdentity(at: root)
            try persist(kind, root: root, id: id)
            return LibraryFolder(root: root, kind: kind, id: id)
        }

        private func persist(_ kind: LibraryFolderKind, root: URL, id: UUID) throws {
            let bookmark = try root.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            defaults.set(
                try JSONEncoder().encode(Selection(kind: kind, bookmark: bookmark, id: id)), forKey: Self.preference)
            rememberNestedLibrary(root, bookmark: bookmark)
        }

        private var canonicalLocalRoot: URL {
            localRoot.deletingLastPathComponent().resolvingSymlinksInPath()
                .appending(path: localRoot.lastPathComponent)
        }

        private var nestedSelections: [String: Data] {
            defaults.dictionary(forKey: Self.nestedPreference) as? [String: Data] ?? [:]
        }

        private func resolveBookmark(_ bookmark: Data, stale: inout Bool) throws -> URL {
            try URL(
                resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting], relativeTo: nil,
                bookmarkDataIsStale: &stale)
        }

        private func rememberActiveNestedLibrary() {
            guard let data = defaults.data(forKey: Self.preference),
                let saved = try? JSONDecoder().decode(Selection.self, from: data)
            else { return }
            var stale = false
            if let root = try? resolveBookmark(saved.bookmark, stale: &stale) {
                rememberNestedLibrary(root, bookmark: saved.bookmark)
            }
        }

        private func rememberNestedLibrary(_ url: URL, bookmark: Data) {
            let root = url.standardizedFileURL.resolvingSymlinksInPath()
            let local = canonicalLocalRoot.standardizedFileURL
            guard root.path != local.path, root.pathComponents.starts(with: local.pathComponents) else { return }
            var saved = nestedSelections
            if saved[root.path] != bookmark {
                saved[root.path] = bookmark
                defaults.set(saved, forKey: Self.nestedPreference)
            }
        }

        private func openLocal() throws -> LibraryFolder {
            try FileManager.default.createDirectory(
                at: localRoot, withIntermediateDirectories: true, attributes: StudioFilePermissions.directory)
            try checkFolder(localRoot)
            protectExistingLocal()
            let marker = localRoot.appending(path: Self.markerName)
            let markerExists = FileManager.default.fileExists(atPath: marker.path)
            let id = try Self.initializeIdentity(at: localRoot)
            if !markerExists { try StudioFilePermissions.protect(marker) }
            return LibraryFolder(root: localRoot, kind: .local, id: id)
        }

        private func protectExistingLocal(excluding selected: URL? = nil) {
            guard FileManager.default.fileExists(atPath: localRoot.path) else { return }
            let root = canonicalLocalRoot.standardizedFileURL
            var excluded = Set(
                nestedSelections.compactMap { path, bookmark -> String? in
                    var stale = false
                    let resolved = (try? resolveBookmark(bookmark, stale: &stale)) ?? URL(fileURLWithPath: path)
                    let folder = resolved.standardizedFileURL.resolvingSymlinksInPath()
                    guard folder.path != root.path, folder.pathComponents.starts(with: root.pathComponents) else {
                        return nil
                    }
                    return folder.path
                })
            if let selected = selected?.standardizedFileURL, selected.pathComponents.starts(with: root.pathComponents) {
                excluded.insert(selected.path)
            }
            StudioFilePermissions.migrateTree(root, excluding: excluded)
        }

        private func checkFolder(_ url: URL) throws {
            guard url.isFileURL,
                let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                values.isDirectory == true, values.isSymbolicLink != true
            else { throw LibraryFolderError.unavailable }
            guard FileManager.default.isWritableFile(atPath: url.path) else { throw LibraryFolderError.readOnly }
        }

        /// Creates the library marker once. Reopening a library preserves its identifier across Finder moves.
        @discardableResult
        public static func initializeIdentity(at root: URL) throws -> UUID {
            let marker = root.appending(path: markerName)
            if !FileManager.default.fileExists(atPath: marker.path) {
                try LibraryFileAccess.write(at: marker) { url in
                    let placeholder = root.appending(path: ".\(markerName).icloud")
                    if FileManager.default.fileExists(atPath: placeholder.path) {
                        try FileManager.default.startDownloadingUbiquitousItem(at: url)
                        throw LibraryFolderError.waitingForDownload
                    }
                    if !FileManager.default.fileExists(atPath: url.path) {
                        try JSONEncoder().encode(UUID()).write(to: url, options: .withoutOverwriting)
                    }
                }
            }
            return try identifier(at: root)
        }

        /// Reads the stable identity used to keep private drafts attached to the correct library.
        public static func identifier(at root: URL) throws -> UUID {
            try LibraryFileAccess.read(at: root.appending(path: markerName)) { url in
                guard
                    let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
                    ),
                    values.isRegularFile == true, values.isSymbolicLink != true, let size = values.fileSize, size < 128,
                    let id = try? JSONDecoder().decode(UUID.self, from: Data(contentsOf: url))
                else { throw LibraryFolderError.changedLibrary }
                return id
            }
        }
    }
#endif

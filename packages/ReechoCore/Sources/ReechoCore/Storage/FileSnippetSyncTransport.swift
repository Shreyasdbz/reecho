// Exchanges snippet snapshots through a Finder-selected folder.

#if os(macOS)
    import Foundation

    /// A coordinated file transport; any network delivery is the selected folder provider's responsibility.
    public struct FileSnippetSyncTransport: SnippetSyncTransport {
        public let destination: UUID
        private let root: URL
        private static let markerName = "reecho-snippet-folder-v1"
        private var marker: URL { root.appending(path: Self.markerName) }

        /// Setup errors that do not change local snippets or the selected folder.
        public enum SetupError: LocalizedError {
            case alreadyCreated, waitingForMarker

            public var errorDescription: String? {
                switch self {
                case .alreadyCreated: "This folder already has snippet sync set up. Choose Join Existing Folder."
                case .waitingForMarker: "Waiting for this folder’s snippet sync setup."
                }
            }
        }

        /// Sets up a new sync folder without replacing an existing marker.
        public static func create(_ folder: URL) throws -> Self {
            let root = folder.resolvingSymlinksInPath()
            let marker = root.appending(path: markerName)
            let id = UUID()
            do {
                try LibraryFileAccess.write(at: marker) { url in
                    let placeholder = url.deletingLastPathComponent().appending(path: ".\(markerName).icloud")
                    guard !FileManager.default.fileExists(atPath: placeholder.path) else {
                        throw SetupError.alreadyCreated
                    }
                    try Data(id.uuidString.utf8).write(to: url, options: .withoutOverwriting)
                }
            } catch CocoaError.fileWriteFileExists, LibraryFolderError.waitingForDownload {
                throw SetupError.alreadyCreated
            }
            return Self(root: root, destination: id)
        }

        /// Joins a previously set up folder; never writes or replaces an identity marker.
        public static func join(_ folder: URL) throws -> Self {
            let root = folder.resolvingSymlinksInPath()
            let id: UUID
            do {
                id = try LibraryFileAccess.read(at: root.appending(path: markerName), readID)
            } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile, LibraryFolderError.waitingForDownload {
                throw SetupError.waitingForMarker
            }
            return Self(root: root, destination: id)
        }

        /// Reconnects without creating a folder or changing its identity.
        public init(folder: URL, expected: UUID) {
            self.init(root: folder.resolvingSymlinksInPath(), destination: expected)
        }

        private init(root: URL, destination: UUID) {
            self.root = root
            self.destination = destination
        }

        public func snapshots() throws -> [UUID: Data] {
            try checkIdentity()
            let files = try LibraryFileAccess.read(at: root) {
                try FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)
            }
            var snapshots: [UUID: Data] = [:]
            for item in files {
                let name = item.lastPathComponent
                let relative =
                    name.hasPrefix(".") && name.hasSuffix(".icloud")
                    ? String(name.dropFirst().dropLast(".icloud".count)) : name
                guard relative.hasPrefix("reecho-snippets-"), relative.hasSuffix(".json"),
                    let writer = UUID(
                        uuidString: String(relative.dropFirst("reecho-snippets-".count).dropLast(".json".count)))
                else { continue }
                let data = try LibraryFileAccess.read(at: url(for: writer)) { try Self.read($0) }
                snapshots[writer] = data
            }
            try checkIdentity()
            return snapshots
        }

        public func publish(
            _ data: Data, writer: UUID, replacing previous: Data?,
            authorize: (_ write: () throws -> Void) throws -> Void
        ) throws {
            try checkIdentity()
            try LibraryFileAccess.write(at: url(for: writer)) { file in
                let existing: Data?
                do { existing = try Self.read(file) } catch CocoaError.fileReadNoSuchFile { existing = nil }
                guard existing == previous else { throw SnippetSyncError.changedDuringSync }
                try authorize {
                    try data.write(to: file, options: .atomic)
                    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
                }
            }
        }

        private func checkIdentity() throws {
            guard try LibraryFileAccess.read(at: marker, Self.readID) == destination else {
                throw SnippetSyncError.changedFolder
            }
        }

        private func url(for writer: UUID) -> URL {
            root.appending(path: "reecho-snippets-\(writer.uuidString).json")
        }

        private static func readID(_ url: URL) throws -> UUID {
            guard let id = UUID(uuidString: String(decoding: try read(url, limit: 36), as: UTF8.self)) else {
                throw SnippetSyncError.changedFolder
            }
            return id
        }

        private static func read(_ url: URL, limit: Int = SnippetSyncDocument.maxBytes) throws -> Data {
            let info = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey])
            guard info.isRegularFile == true, info.isSymbolicLink != true,
                let size = info.fileSize, size <= limit
            else { throw SnippetSyncError.invalid }
            return try Data(contentsOf: url)
        }
    }
#endif

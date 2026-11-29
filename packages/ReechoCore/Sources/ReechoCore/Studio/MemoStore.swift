// Stores one recording per directory. Private local drafts survive a quit or unavailable library.

#if os(macOS)
    import AVFoundation
    import Foundation

    /// The identity and creation time travel with a voice memo to other Macs.
    public struct VoiceMemo: Codable, Identifiable, Hashable, Sendable {
        public let id: UUID
        public let createdAt: Date
        /// Seconds of recorded audio. Older recordings acquire a duration in the player when opened.
        public let duration: TimeInterval?

        public init(id: UUID = UUID(), createdAt: Date = Date(), duration: TimeInterval? = nil) {
            self.id = id
            self.createdAt = createdAt
            self.duration = duration
        }
    }

    /// A draft has audio on this Mac and has not yet been published into its chosen library.
    public struct MemoEntry: Identifiable, Hashable, Sendable {
        public let memo: VoiceMemo
        public let isDraft: Bool
        public let preview: String?
        public var id: UUID { memo.id }

        public init(memo: VoiceMemo, isDraft: Bool, preview: String? = nil) {
            self.memo = memo
            self.isDraft = isDraft
            self.preview = preview
        }
    }

    /// A catalog can show its readable memos even if one item's metadata is still in iCloud.
    public struct MemoCatalog: Sendable {
        public var entries: [MemoEntry] = []
        public var warnings: [String] = []
    }

    /// File operations run off the main actor; sync-provider coordination never blocks the recorder.
    public struct MemoStore: Sendable {
        private let library: URL
        private let libraryID: UUID
        private let drafts: URL
        private var collection: URL { library.appendingPathComponent("Memos", isDirectory: true) }

        public init(library: URL, drafts: URL) throws {
            try self.init(library: library, identity: LibraryFolderStore.identifier(at: library), drafts: drafts)
        }

        /// Uses the already resolved selection. Each subsequent disk transaction validates that identity.
        public init(library: URL, identity: UUID, drafts: URL) {
            self.library = library
            libraryID = identity
            self.drafts = drafts.appendingPathComponent(identity.uuidString, isDirectory: true)
        }

        /// Starts an unpublished memo in local storage. The recorder writes directly to the returned URL.
        public func begin(_ memo: VoiceMemo) throws -> URL {
            try ensureCollection()
            try FileManager.default.createDirectory(at: drafts, withIntermediateDirectories: true)
            let directory = folder(memo.id, in: drafts)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
            do {
                try JSONEncoder().encode(memo).write(
                    to: directory.appendingPathComponent("memo.json"), options: .atomic)
                return directory.appendingPathComponent("recording.caf")
            } catch {
                try? FileManager.default.removeItem(at: directory)
                throw error
            }
        }

        /// Call only when capture failed before starting. Completed and interrupted audio must be retained.
        public func discardUnstarted(_ memo: VoiceMemo) throws {
            try FileManager.default.removeItem(at: folder(memo.id, in: drafts))
        }

        /// Publishes the completed audio, then removes the local draft. Retrying a completed copy is idempotent.
        public func publish(_ memo: VoiceMemo) throws {
            try ensureCollection()
            let source = folder(memo.id, in: drafts)
            try requireDirectory(source)
            let target = folder(memo.id, in: collection)
            try LibraryFileAccess.write(at: target) { destination in
                if FileManager.default.fileExists(atPath: destination.path) {
                    // A crash may have happened between rename and draft removal. Only discard a duplicate.
                    try requireDirectory(destination)
                    let published = try member("recording.caf", in: destination)
                    let original = try member("recording.caf", in: source)
                    guard FileManager.default.contentsEqual(atPath: published.path, andPath: original.path) else {
                        throw MemoError.conflict
                    }
                } else {
                    _ = try member("recording.caf", in: source)
                    let replacement = try FileManager.default.url(
                        for: .itemReplacementDirectory, in: .userDomainMask,
                        appropriateFor: destination.deletingLastPathComponent(), create: true)
                    defer { try? FileManager.default.removeItem(at: replacement) }
                    let staged = replacement.appendingPathComponent(memo.id.uuidString, isDirectory: true)
                    try FileManager.default.copyItem(at: source, to: staged)
                    // The draft is local here. Browsing a cloud library must only read metadata.
                    let audio = try member("recording.caf", in: staged)
                    if let file = try? AVAudioFile(forReading: audio), file.fileFormat.sampleRate > 0 {
                        let duration = Double(file.length) / file.fileFormat.sampleRate
                        if duration.isFinite && duration > 0 {
                            let metadata = VoiceMemo(id: memo.id, createdAt: memo.createdAt, duration: duration)
                            try JSONEncoder().encode(metadata).write(
                                to: staged.appendingPathComponent("memo.json"), options: .atomic)
                        }
                    }
                    try FileManager.default.moveItem(at: staged, to: destination)
                }
            }
            try FileManager.default.removeItem(at: source)
        }

        /// Reads lightweight manifests only. A failed publication appears as a recoverable local draft.
        public func catalog() throws -> MemoCatalog {
            var catalog = MemoCatalog()
            try ensureCollection()
            for (parent, isDraft) in [(collection, false), (drafts, true)] {
                if isDraft && !FileManager.default.fileExists(atPath: parent.path) { continue }
                let directories = try LibraryFileAccess.read(at: parent) { url in
                    try FileManager.default.contentsOfDirectory(
                        at: url, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                        options: .skipsHiddenFiles)
                }
                for directory in directories {
                    guard let id = UUID(uuidString: directory.lastPathComponent) else { continue }
                    do {
                        try requireDirectory(directory)
                        let metadata = directory.appendingPathComponent("memo.json")
                        let memo = try LibraryFileAccess.read(at: metadata) { url in
                            try requireRegularFile(url)
                            return try JSONDecoder().decode(VoiceMemo.self, from: Data(contentsOf: url))
                        }
                        guard memo.id == id else { throw MemoError.invalidMemo }
                        // Prefer the draft on a publish conflict so its original audio remains actionable.
                        if isDraft { catalog.entries.removeAll { $0.id == id } }
                        let preview = isDraft ? nil : localPreview(in: directory)
                        catalog.entries.append(MemoEntry(memo: memo, isDraft: isDraft, preview: preview))
                    } catch {
                        catalog.warnings.append(error.localizedDescription)
                    }
                }
            }
            catalog.entries.sort { ($0.memo.createdAt, $0.id.uuidString) > ($1.memo.createdAt, $1.id.uuidString) }
            return catalog
        }

        /// Opens the file while coordinated. Players and readers can retain their open file descriptors.
        public func readAudio<T>(_ entry: MemoEntry, _ open: (URL) throws -> T) throws -> T {
            let directory = folder(entry.id, in: entry.isDraft ? drafts : collection)
            if !entry.isDraft {
                try verifyLibrary()
                try requireDirectory(collection)
            }
            try requireDirectory(directory)
            return try LibraryFileAccess.read(at: directory.appendingPathComponent("recording.caf")) { url in
                try requireRegularFile(url)
                return try open(url)
            }
        }

        /// A nil transcript can be retried. An empty transcript means the engine found no speech.
        public func transcript(_ id: UUID) throws -> String? {
            try verifyLibrary()
            try requireDirectory(collection)
            let directory = folder(id, in: collection)
            try requireDirectory(directory)
            let url = directory.appendingPathComponent("transcript.txt")
            guard
                FileManager.default.fileExists(atPath: url.path)
                    || FileManager.default.fileExists(
                        atPath: directory.appendingPathComponent(".transcript.txt.icloud").path)
            else { return nil }
            return try LibraryFileAccess.read(at: url) { url in
                try requireRegularFile(url)
                return try String(contentsOf: url, encoding: .utf8)
            }
        }

        /// Publishes a complete transcript without recreating a deleted memo or overwriting a synced edit.
        public func saveTranscript(_ text: String, for id: UUID) throws {
            try verifyLibrary()
            try requireDirectory(collection)
            let directory = folder(id, in: collection)
            try requireDirectory(directory)
            try LibraryFileAccess.write(at: directory.appendingPathComponent("transcript.txt")) { url in
                guard !FileManager.default.fileExists(atPath: url.path),
                    !FileManager.default.fileExists(
                        atPath: directory.appendingPathComponent(".transcript.txt.icloud").path)
                else { return }
                try Data(text.utf8).write(to: url, options: .atomic)
            }
        }

        /// Removes the chosen memo including its audio and transcript.
        public func delete(_ entry: MemoEntry) throws {
            if !entry.isDraft {
                try verifyLibrary()
                try requireDirectory(collection)
            }
            let url = folder(entry.id, in: entry.isDraft ? drafts : collection)
            try requireDirectory(url)
            try LibraryFileAccess.write(at: url, options: .forDeleting) { try FileManager.default.removeItem(at: $0) }
        }

        /// Read only the opening text of resident transcripts. Browsing must never hydrate large remote memos.
        private func localPreview(in directory: URL) -> String? {
            let url = directory.appendingPathComponent("transcript.txt")
            guard FileManager.default.fileExists(atPath: url.path),
                let info = try? url.resourceValues(forKeys: [
                    .ubiquitousItemDownloadingStatusKey, .isRegularFileKey, .isSymbolicLinkKey,
                ]),
                info.isRegularFile == true, info.isSymbolicLink != true,
                info.ubiquitousItemDownloadingStatus == nil || info.ubiquitousItemDownloadingStatus == .current
            else { return nil }
            return try? LibraryFileAccess.read(at: url) { url in
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                let data = try handle.read(upToCount: 256) ?? Data()
                let excerpt = String(decoding: data, as: UTF8.self).prefix(64).split(whereSeparator: { $0.isWhitespace }
                )
                .joined(separator: " ")
                return excerpt.isEmpty ? nil : excerpt
            }
        }

        private func verifyLibrary() throws {
            try requireDirectory(library)
            guard try LibraryFolderStore.identifier(at: library) == libraryID else {
                throw LibraryFolderError.changedLibrary
            }
        }

        private func ensureCollection() throws {
            try verifyLibrary()
            if FileManager.default.fileExists(atPath: collection.path) {
                try requireDirectory(collection)
                return
            }
            try LibraryFileAccess.write(at: collection) { url in
                if !FileManager.default.fileExists(atPath: url.path) {
                    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
                }
                try requireDirectory(url)
            }
        }

        private func folder(_ id: UUID, in parent: URL) -> URL {
            parent.appendingPathComponent(id.uuidString, isDirectory: true)
        }

        private func member(_ name: String, in directory: URL) throws -> URL {
            let url = directory.appendingPathComponent(name)
            try requireRegularFile(url)
            return url
        }

        private func requireDirectory(_ url: URL) throws {
            let info = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard info.isDirectory == true, info.isSymbolicLink != true else { throw MemoError.invalidMemo }
        }

        private func requireRegularFile(_ url: URL) throws {
            let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard info.isRegularFile == true, info.isSymbolicLink != true else { throw MemoError.invalidMemo }
        }
    }

    /// Errors that can be shown directly in Studio.
    public enum MemoError: LocalizedError {
        case conflict, invalidMemo, invalidAudio, cannotRecord

        public var errorDescription: String? {
            switch self {
            case .conflict: "Another recording already uses this memo’s ID. Your original is still on this Mac."
            case .invalidMemo: "This memo contains unreadable or unexpected files."
            case .invalidAudio: "The recording could not be read. Its audio has been kept."
            case .cannotRecord: "Recording could not start. Check your microphone in System Settings and try again."
            }
        }
    }
#endif

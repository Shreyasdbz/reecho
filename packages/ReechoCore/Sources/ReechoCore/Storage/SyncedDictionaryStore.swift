// A per-library dictionary with a durable local replica and one portable snapshot per writing Mac.
#if os(macOS)
    import Foundation

    /// A dictionary that can be used offline. File-provider work is explicit and never runs on a pipeline read.
    public final class SyncedDictionaryStore: DictionaryStore, @unchecked Sendable {
        private struct Word: Codable, Equatable {
            let term: String
            let aliases: [String]
            let replacement: String?
            let createdAt: Date
            let modifiedAt: Date

            init(_ entry: DictionaryEntry) {
                term = entry.term
                aliases = entry.aliases
                replacement = entry.replacement
                createdAt = entry.createdAt
                modifiedAt = entry.modifiedAt
            }

            func entry(id: UUID) -> DictionaryEntry {
                DictionaryEntry(
                    id: id, term: term, aliases: aliases, replacement: replacement, createdAt: createdAt,
                    modifiedAt: modifiedAt)
            }
        }

        private struct Revision: Codable, Equatable {
            let id: UUID
            let writer: UUID
            let generation: Int64
            let word: Word?

            // Deletion permanently retires this ID. A deliberate re-add gets a new ID. Concurrent edits converge without wall-clock comparisons.
            func precedes(_ other: Self) -> Bool {
                if (word == nil) != (other.word == nil) { return other.word == nil }
                if generation != other.generation { return generation < other.generation }
                if writer != other.writer { return writer.uuidString < other.writer.uuidString }
                return id.uuidString < other.id.uuidString
            }
        }
        private struct Document: Codable {
            let schema: Int
            let library: UUID
            let writer: UUID
            var revisions: [UUID: Revision]
        }

        private let lock = NSLock()
        private let syncLock = NSLock()
        private let cache: URL
        private var document: Document

        /// Opens the Mac's local copy. Only the first explicit opt-in seeds it with existing words.
        public init(cacheDirectory: URL, library: UUID, seed: [DictionaryEntry]) throws {
            cache = cacheDirectory.appending(path: library.uuidString + ".json")
            if FileManager.default.fileExists(atPath: cache.path) {
                document = try Self.decode(cache, library: library)
            } else {
                let writer = UUID()
                var revisions: [UUID: Revision] = [:]
                for entry in seed {
                    revisions[entry.id] = Revision(
                        id: entry.id, writer: writer, generation: 1, word: Word(try entry.validated()))
                }
                document = Document(schema: 1, library: library, writer: writer, revisions: revisions)
                try FileManager.default.createDirectory(
                    at: cacheDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                try Self.encode(document).write(to: cache, options: .withoutOverwriting)
            }
        }

        public func entries(matching query: String) -> [DictionaryEntry] {
            let terms = HistorySearch.terms(of: query)
            return lock.withLock {
                Self.visible(document).values.compactMap { $0.word?.entry(id: $0.id) }.filter { $0.matches(terms) }
                    .sorted(by: DictionaryEntry.listOrder)
            }
        }

        // Macs can independently add the same spelling under different IDs. Show one winner on every Mac.
        private static func visible(_ document: Document) -> [String: Revision] {
            var result: [String: Revision] = [:]
            for revision in document.revisions.values {
                guard let word = revision.word else { continue }
                let key = DictionaryEntry.folded(word.term)
                if result[key]?.precedes(revision) != false { result[key] = revision }
            }
            return result
        }

        @discardableResult public func save(_ entry: DictionaryEntry) throws -> DictionaryEntry {
            let entry = try entry.validated()
            let key = DictionaryEntry.folded(entry.term)
            try mutate { doc in
                if let prior = doc.revisions[entry.id], prior.word == nil { throw LibraryDictionaryError.deleted }
                if let other = Self.visible(doc)[key], other.id != entry.id {
                    throw DictionaryError.duplicate(entry.term)
                }
                if let old = doc.revisions[entry.id]?.word, DictionaryEntry.folded(old.term) != key {
                    try Self.removeSpelling(old.term, in: &doc)
                }
                try Self.set(entry.id, word: Word(entry), in: &doc)
            }
            return entry
        }

        public func delete(_ id: UUID) throws {
            try mutate { doc in
                if let word = doc.revisions[id]?.word { try Self.removeSpelling(word.term, in: &doc) }
            }
        }

        public func deleteAll() throws {
            try mutate { doc in
                for revision in doc.revisions.values where revision.word != nil {
                    try Self.set(revision.id, word: nil, in: &doc)
                }
            }
        }

        private static func removeSpelling(_ term: String, in doc: inout Document) throws {
            let key = DictionaryEntry.folded(term)
            for revision in doc.revisions.values {
                if let word = revision.word, DictionaryEntry.folded(word.term) == key {
                    try set(revision.id, word: nil, in: &doc)
                }
            }
        }

        private static func set(_ id: UUID, word: Word?, in doc: inout Document) throws {
            let current = doc.revisions[id]?.generation ?? 0
            guard current < Int64.max - 1 else { throw LibraryDictionaryError.invalid }
            doc.revisions[id] = Revision(id: id, writer: doc.writer, generation: current + 1, word: word)
        }

        private func mutate(_ body: (inout Document) throws -> Void) throws {
            try lock.withLock {
                var next = document
                try body(&next)
                guard next.revisions != document.revisions else { return }
                try Self.encode(next).write(to: cache, options: .atomic)
                document = next
            }
        }

        /// Merges every available device replica, then publishes this Mac's revisions. Call from a background task.
        /// The snapshot is safe to retry after interruption. Existing local edits survive provider failures.
        public func synchronize(in root: URL, isActive: () -> Bool = { true }) throws {
            try syncLock.withLock {
                guard isActive() else { throw CancellationError() }
                let (expected, writer) = lock.withLock { (document.library, document.writer) }
                guard try LibraryFolderStore.identifier(at: root) == expected else {
                    throw LibraryFolderError.changedLibrary
                }
                let folder = root.appending(path: "Dictionary", directoryHint: .isDirectory)
                if !FileManager.default.fileExists(atPath: folder.path) {
                    try LibraryFileAccess.write(at: folder) { url in
                        if !FileManager.default.fileExists(atPath: url.path) {
                            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
                        }
                    }
                }
                let files = try LibraryFileAccess.read(at: folder) { url in
                    let info = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                    guard info.isDirectory == true, info.isSymbolicLink != true else {
                        throw LibraryDictionaryError.invalid
                    }
                    return try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
                }
                var incoming: [UUID: Revision] = [:]
                var previous: Document?
                for item in files {
                    let url = Self.documentURL(for: item)
                    guard url.pathExtension == "json",
                        let device = UUID(uuidString: url.deletingPathExtension().lastPathComponent)
                    else { continue }
                    let remote = try LibraryFileAccess.read(at: url) { try Self.decode($0, library: expected) }
                    guard remote.writer == device, remote.revisions.values.allSatisfy({ $0.writer == device }) else {
                        throw LibraryDictionaryError.invalid
                    }
                    if writer == device { previous = remote }
                    for revision in remote.revisions.values { try Self.merge(revision, into: &incoming) }
                }
                try mutate { next in
                    for revision in incoming.values { try Self.merge(revision, into: &next.revisions) }
                }
                let outbound = lock.withLock {
                    Document(
                        schema: 1, library: expected, writer: writer,
                        revisions: document.revisions.filter { $0.value.writer == writer })
                }
                guard !(previous == nil && outbound.revisions.isEmpty), previous?.revisions != outbound.revisions else {
                    return
                }
                let path = folder.appending(path: writer.uuidString + ".json")
                let data = try Self.encode(outbound)
                try LibraryFileAccess.write(at: path) { url in
                    guard isActive() else { throw CancellationError() }
                    if FileManager.default.fileExists(atPath: url.path) {
                        let disk = try Self.decode(url, library: expected)
                        guard disk.writer == writer, disk.revisions == previous?.revisions else {
                            throw LibraryDictionaryError.changedDuringSync
                        }
                    } else if previous != nil {
                        throw LibraryDictionaryError.changedDuringSync
                    }
                    try data.write(to: url, options: .atomic)
                }
            }
        }

        private static func merge(_ candidate: Revision, into revisions: inout [UUID: Revision]) throws {
            if let old = revisions[candidate.id] {
                if old.writer == candidate.writer, old.generation == candidate.generation, old != candidate {
                    throw LibraryDictionaryError.invalid
                }
                guard old.precedes(candidate) else { return }
            }
            revisions[candidate.id] = candidate
        }

        private static func documentURL(for item: URL) -> URL {
            let name = item.lastPathComponent
            guard name.hasPrefix("."), name.hasSuffix(".json.icloud") else { return item }
            return item.deletingLastPathComponent().appending(path: String(name.dropFirst().dropLast(".icloud".count)))
        }

        private static func encode(_ document: Document) throws -> Data {
            let data = try JSONEncoder().encode(document)
            guard data.count <= 16 * 1024 * 1024 else { throw LibraryDictionaryError.tooLarge }
            return data
        }

        private static func decode(_ url: URL, library: UUID) throws -> Document {
            let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            guard info.isRegularFile == true, info.isSymbolicLink != true, let size = info.fileSize,
                size <= 16 * 1024 * 1024
            else { throw LibraryDictionaryError.invalid }
            let doc = try JSONDecoder().decode(Document.self, from: Data(contentsOf: url))
            guard doc.schema == 1, doc.library == library else { throw LibraryDictionaryError.invalid }
            for (id, revision) in doc.revisions {
                guard id == revision.id, revision.generation > 0, revision.generation < Int64.max else {
                    throw LibraryDictionaryError.invalid
                }
                if let word = revision.word, (try word.entry(id: id).validated()) != word.entry(id: id) {
                    throw LibraryDictionaryError.invalid
                }
            }
            return doc
        }
    }

    /// A damaged or incompatible replica suspends sync while the local dictionary stays usable.
    public enum LibraryDictionaryError: LocalizedError {
        case invalid, changedDuringSync, tooLarge, deleted

        public var errorDescription: String? {
            switch self {
            case .invalid:
                "A dictionary file is damaged or uses a different format. Your local words are still available."
            case .changedDuringSync: "The dictionary changed during sync. Try syncing again."
            case .deleted: "This word was removed. Add it again to create a new entry."
            case .tooLarge: "This dictionary exceeds the supported document size."
            }
        }
    }
#endif

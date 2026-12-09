// A reusable text block invoked only by a complete, explicit dictation command.

import Foundation

/// A local plain-text snippet and the name spoken to insert it.
public struct SpokenSnippet: Codable, Equatable, Identifiable, Sendable {
    public static let cue = "Insert snippet"
    public let id: UUID
    public var name: String
    public var text: String

    public init(id: UUID = UUID(), name: String = "", text: String = "") {
        self.id = id
        self.name = name
        self.text = text
    }

    /// Normalizes the name without altering the text that will be inserted.
    public func validated() throws -> Self {
        let words = Self.words(name)
        guard (1...4).contains(words.count), name.count <= 60,
            words.allSatisfy({ $0.allSatisfy(\.isLetter) })
        else { throw ValidationError.invalidName }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, text.count <= 4_000
        else { throw ValidationError.invalidText }
        return Self(id: id, name: words.joined(separator: " "), text: text)
    }

    /// The name in a complete command. Accidental mentions inside a sentence are not commands.
    static func requestedName(in command: String) -> String? {
        guard !command.contains(where: \.isNewline) else { return nil }
        var clean = command.trimmingCharacters(in: .whitespaces)
        if clean.last == "." { clean.removeLast() }
        let parts = words(clean.lowercased())
        let name = parts.dropFirst(2)
        guard parts.prefix(2).joined(separator: " ") == cue.lowercased(), (1...4).contains(name.count),
            name.allSatisfy({ $0.allSatisfy(\.isLetter) })
        else { return nil }
        return name.joined(separator: " ")
    }

    private static func words(_ name: String) -> [Substring] {
        name.split(whereSeparator: \.isWhitespace)
    }

    /// Validation issues that can be corrected in the snippet editor.
    public enum ValidationError: Error, LocalizedError {
        case invalidName, invalidText, duplicateName

        public var errorDescription: String? {
            switch self {
            case .invalidName: "Use one to four words with letters only, up to 60 characters."
            case .invalidText: "Enter up to 4,000 characters of text."
            case .duplicateName: "A snippet already uses this name."
            }
        }
    }
}

/// Local snippet storage, separate from Dictionary export and sync data.
public final class SpokenSnippetStore: @unchecked Sendable {
    let url: URL
    let lock = NSLock()
    let exchangeLock = NSLock()

    public init(url: URL) { self.url = url }

    /// Loads the last saved snapshot. A missing file is an empty collection.
    public func entries() throws -> [SpokenSnippet] {
        try lock.withLock {
            if let replica = try loadReplica() { return replica.visible }
            return try legacyEntries()
        }
    }

    func legacyEntries() throws -> [SpokenSnippet] {
        do {
            return try JSONDecoder().decode([SpokenSnippet].self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
    }

    /// Validates and replaces the snapshot, preserving multiline text verbatim.
    public func save(_ entries: [SpokenSnippet]) throws {
        try lock.withLock { try replace(entries) }
    }

    /// Saves one snippet without replacing unrelated changes from another Mac.
    public func upsert(_ snippet: SpokenSnippet) throws {
        try upsert(snippet, replacing: nil)
    }

    /// Saves an edit only if the displayed original still matches the current snippet.
    public func upsert(_ snippet: SpokenSnippet, replacing original: SpokenSnippet?) throws {
        try lock.withLock {
            let replica = try loadReplica()
            let current = try replica?.visible ?? legacyEntries()
            if let original {
                let latest =
                    if let replica {
                        replica.liveSnippet(id: snippet.id)
                    } else {
                        current.first { $0.id == snippet.id }
                    }
                guard latest == original else { throw SnippetSyncError.staleDraft }
            }
            try replace(current.filter { $0.id != snippet.id } + [snippet])
        }
    }

    /// Removes a snippet without replacing unrelated changes from another Mac.
    public func delete(_ id: UUID) throws {
        try lock.withLock {
            let current = try loadReplica()?.visible ?? legacyEntries()
            try replace(current.filter { $0.id != id })
        }
    }

    func replace(_ entries: [SpokenSnippet]) throws {
        let entries = try entries.map { try $0.validated() }
        guard Set(entries.map { $0.name.lowercased() }).count == entries.count
        else { throw SpokenSnippet.ValidationError.duplicateName }
        guard Set(entries.map(\.id)).count == entries.count else { throw SnippetSyncError.invalid }
        if var replica = try loadReplica() {
            try replica.replace(entries)
            try saveReplica(replica)
        } else {
            try Self.writeLocal(JSONEncoder().encode(entries), to: url)
        }
    }

    static func writeLocal(_ data: Data, to url: URL) throws {
        let files = FileManager.default
        try files.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try data.write(to: url, options: .atomic)
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

/// Expands a complete spoken command before formatting has touched its words.
public struct SpokenSnippetStage: Stage {
    public let id = "spoken-snippets"
    private let store: SpokenSnippetStore

    public init(store: SpokenSnippetStore) { self.store = store }

    public func process(_ payload: PipelinePayload) async throws -> PipelinePayload {
        guard let name = SpokenSnippet.requestedName(in: payload.text),
            let snippet = try store.entries().first(where: { $0.name.lowercased() == name })
        else { return payload }
        var payload = payload
        payload.text = snippet.text
        payload.hasVerbatimText = true
        return payload
    }
}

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

/// A local, atomic snapshot separate from the Dictionary export and sync data.
public struct SpokenSnippetStore: Sendable {
    private let url: URL

    public init(url: URL) { self.url = url }

    /// Loads the last saved snapshot. A missing file is an empty collection.
    public func entries() throws -> [SpokenSnippet] {
        do {
            return try JSONDecoder().decode([SpokenSnippet].self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
    }

    /// Validates and replaces the snapshot, preserving multiline text verbatim.
    public func save(_ entries: [SpokenSnippet]) throws {
        let entries = try entries.map { try $0.validated() }
        guard Set(entries.map { $0.name.lowercased() }).count == entries.count
        else { throw SpokenSnippet.ValidationError.duplicateName }
        let files = FileManager.default
        try files.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(entries).write(to: url, options: .atomic)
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

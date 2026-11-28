// WordLexicon.swift
// Tells ordinary words from words the speech engine made up. The vocabulary
// matcher only makes a sounds-similar replacement when the engine wrote
// something that is not an ordinary word, which is what keeps "whisper" from
// turning into a dictionary entry spelled "Wispr". See ADR 0007.

import Foundation

/// A list of ordinary words.
public protocol WordLexicon: Sendable {
    /// Whether the word, in lowercase, is an ordinary word or a common name.
    func contains(_ word: String) -> Bool
}

/// A lexicon held as a set. Used by tests and for languages without a bundled list.
public struct SetLexicon: WordLexicon {
    private let words: Set<String>

    public init(_ words: Set<String>) {
        self.words = words
    }

    public func contains(_ word: String) -> Bool { words.contains(word) }
}

/// The bundled English word list: about 73,000 common words, inflections and names from SCOWL
/// (sizes 10 to 50, all spelling variants). Loaded on first use and kept for the life of the process.
public struct EnglishLexicon: WordLexicon {
    private static let words: Set<String> = {
        guard let url = Bundle.module.url(forResource: "english-words", withExtension: "txt"),
            let text = try? String(contentsOf: url, encoding: .utf8)
        else { return [] }
        return Set(text.split(separator: "\n").map(String.init))
    }()

    public init() {}

    /// Number of words in the list; zero means the resource is missing from the build.
    public static var count: Int { words.count }

    public func contains(_ word: String) -> Bool { Self.words.contains(word) }
}

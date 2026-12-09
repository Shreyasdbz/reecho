// VocabularyMatcher.swift
// Applies the personal dictionary to a transcript. Two passes, both whole-word:
//
// 1. Exact: a run of words whose letters equal a term or one of its aliases,
//    ignoring case, spaces, hyphens and accents ("fluid audio", "A D R",
//    "re-echo") is written the dictionary's way.
// 2. Similar: a run of words that is not made of ordinary words and that
//    sounds like, or is spelled nearly like, a term or alias ("Superbase",
//    "Versal") is replaced by that entry.
//
// Ordinary words are never replaced by the second pass. ADR 0007 explains the
// rules and the measurements behind them.

import Foundation

/// One change the dictionary made to a transcript.
public struct VocabularyReplacement: Sendable, Equatable {
    /// How the transcript text was matched to the entry.
    public enum Kind: String, Sendable, Equatable {
        /// The letters equal the term or an alias.
        case exact
        /// The text sounds like, or is spelled nearly like, the term or an alias.
        case similar
    }

    /// The entry that was applied.
    public let entryID: UUID
    /// The text the speech engine wrote.
    public let original: String
    /// The text written instead.
    public let written: String
    public let kind: Kind

    public init(entryID: UUID, original: String, written: String, kind: Kind) {
        self.entryID = entryID
        self.original = original
        self.written = written
        self.kind = kind
    }
}

/// Thresholds of the similar pass.
public struct VocabularyMatcherOptions: Sendable, Equatable {
    /// Most words one term or alias may span in the transcript.
    public var maximumWords = 4
    /// Shortest run of letters the similar pass looks at.
    public var minimumSimilarLength = 4
    /// Spelling similarity (0 to 1) that is enough on its own.
    public var spellingSimilarity = 0.8
    /// Spelling similarity that is enough when the two also have the same sound key.
    public var soundAlikeSpellingSimilarity = 0.55

    public init() {}
}

/// The dictionary prepared for matching. Build it once per set of entries and reuse it.
public struct VocabularyMatcher: Sendable {
    private struct Pattern: Sendable {
        let key: String
        let sound: String
        let entry: Int
        let isPossessive: Bool
    }

    private struct Token {
        /// Range of the word in the transcript, without a trailing possessive.
        let range: Range<String.Index>
        /// The letters and digits of the word, folded to lowercase without accents.
        let key: String
        /// The word in lowercase, as looked up in the lexicon.
        let word: String
        /// Where the word ends when a trailing possessive is counted as part of it.
        let possessiveEnd: String.Index
        /// `key` with the trailing possessive, for terms that are written with one ("Trader Joe's").
        let possessiveKey: String
    }

    private let entries: [DictionaryEntry]
    private let exact: [String: Int]
    /// Spellings that can take the transcript's possessive, separately from the matching plural.
    private let possessive: [String: Int]
    /// Most words an exact match may span: the longest saved spelling, so that none is unreachable.
    private let exactMaximumWords: Int
    /// Patterns for the similar pass, grouped by the length of their key.
    private let byLength: [Int: [Pattern]]
    private let lexicon: (any WordLexicon)?
    private let options: VocabularyMatcherOptions

    /// - Parameters:
    ///   - entries: The dictionary. An earlier entry wins when two claim the same spelling, and a
    ///     term wins over an alias.
    ///   - lexicon: The ordinary words the similar pass leaves alone. Without one there is nothing
    ///     to protect ordinary words, so the similar pass is not run and only exact matches apply.
    public init(
        entries: [DictionaryEntry], lexicon: (any WordLexicon)? = EnglishLexicon(),
        options: VocabularyMatcherOptions = VocabularyMatcherOptions()
    ) {
        self.entries = entries
        self.lexicon = lexicon
        self.options = options
        var exact: [String: Int] = [:]
        var patterns: [Pattern] = []
        var exactMaximumWords = options.maximumWords
        var possessive: [String: Int] = [:]
        // Terms first, then aliases, so a term is never shadowed by another entry's alias.
        for spellings in [entries.map { [$0.term] }, entries.map(\.aliases)] {
            for (index, group) in spellings.enumerated() {
                for spelling in group where Self.isMatchable(spelling) {
                    let key = Self.key(spelling)
                    guard !key.isEmpty else { continue }
                    let isPossessive = Self.hasPossessiveSuffix(spelling)
                    if isPossessive {
                        guard possessive[key] == nil else { continue }
                        possessive[key] = index
                    } else {
                        guard exact[key] == nil else { continue }
                        exact[key] = index
                    }
                    exactMaximumWords = max(exactMaximumWords, Self.tokens(of: spelling).count)
                    guard key.count >= options.minimumSimilarLength else { continue }
                    patterns.append(
                        Pattern(key: key, sound: PhoneticKey.key(key), entry: index, isPossessive: isPossessive))
                }
            }
        }
        self.exact = exact
        self.possessive = possessive
        self.exactMaximumWords = exactMaximumWords
        self.byLength = Dictionary(
            grouping: patterns.filter { !$0.isPossessive || exact[$0.key] == nil }, by: { $0.key.count })
    }

    /// Whether there is nothing to match.
    public var isEmpty: Bool { exact.isEmpty && possessive.isEmpty }

    static func hasPossessiveSuffix(_ word: String) -> Bool {
        ["'s", "’s"].contains(word.suffix(2).lowercased())
    }

    /// The letters and digits of a text, lowercase and without accents: what two spellings are
    /// compared by.
    public static func key(_ text: String) -> String {
        String(
            text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
                .filter { $0.isLetter || $0.isNumber })
    }

    /// Whether a spelling can be found by its letters and digits alone. One that starts or ends with
    /// a symbol ("C++", ".NET") cannot: its key is that of another word ("C", "net"), and the symbol
    /// the engine wrote would be left beside the replacement. Such a term needs a sounds-like spelling.
    static func isMatchable(_ spelling: String) -> Bool {
        let trimmed = spelling.trimmingCharacters(in: .whitespaces)
        guard let first = trimmed.first, let last = trimmed.last else { return false }
        return (first.isLetter || first.isNumber) && (last.isLetter || last.isNumber)
    }

    /// Returns the transcript with dictionary entries applied, and what was changed.
    /// Text that already is written the dictionary's way is not reported as a replacement.
    public func apply(
        to text: String, reportingUnchangedMatches: Bool = false
    ) -> (text: String, replacements: [VocabularyReplacement]) {
        guard !isEmpty else { return (text, []) }
        let tokens = Self.tokens(of: text)
        // For each token that starts a replaced run: the index after the run and the entry.
        var matches: [Int: (end: Int, upper: String.Index, entry: Int, kind: VocabularyReplacement.Kind)] = [:]
        var taken = [Bool](repeating: false, count: tokens.count)

        var start = 0
        while start < tokens.count {
            var matched = false
            for end in stride(from: min(tokens.count, start + exactMaximumWords), to: start, by: -1)
            where Self.isRun(tokens, start..<end, in: text) {
                let last = tokens[end - 1]
                let head = tokens[start..<(end - 1)].map(\.key).joined()
                // A term written with a possessive takes the transcript's possessive with it.
                if last.possessiveKey != last.key, let entry = possessive[head + last.possessiveKey] {
                    matches[start] = (end, last.possessiveEnd, entry, .exact)
                } else if let entry = exact[head + last.key] ?? possessive[head + last.key] {
                    matches[start] = (end, last.range.upperBound, entry, .exact)
                } else {
                    continue
                }
                for index in start..<end { taken[index] = true }
                start = end
                matched = true
                break
            }
            if !matched { start += 1 }
        }

        start = lexicon == nil ? tokens.count : 0
        while start < tokens.count {
            guard !taken[start], let match = bestSimilar(tokens, from: start, taken: taken, in: text) else {
                start += 1
                continue
            }
            matches[start] = (match.end, tokens[match.end - 1].range.upperBound, match.entry, .similar)
            start = match.end
        }

        var output = ""
        var replacements: [VocabularyReplacement] = []
        var position = text.startIndex
        for start in matches.keys.sorted() {
            guard let match = matches[start] else { continue }
            let range = tokens[start].range.lowerBound..<match.upper
            let original = String(text[range])
            let written = entries[match.entry].written
            output += text[position..<range.lowerBound] + written
            position = range.upperBound
            if reportingUnchangedMatches || original != written {
                replacements.append(
                    VocabularyReplacement(
                        entryID: entries[match.entry].id, original: original, written: written, kind: match.kind))
            }
        }
        output += text[position...]
        return (output, replacements)
    }

    /// The best similar match for a run starting at `start`, if any run passes the guards.
    private func bestSimilar(_ tokens: [Token], from start: Int, taken: [Bool], in text: String)
        -> (end: Int, entry: Int)?
    {
        var best: (end: Int, entry: Int, score: Double)?
        for end in (start + 1)...min(tokens.count, start + options.maximumWords) {
            guard !taken[end - 1], Self.isRun(tokens, start..<end, in: text) else { break }
            let run = tokens[start..<end]
            // The engine has to have written something that is not an ordinary word.
            guard !run.allSatisfy({ isOrdinary($0) }) else { continue }
            let key = run.map(\.key).joined()
            guard key.count >= options.minimumSimilarLength else { continue }
            let sound = PhoneticKey.key(key)
            for length in max(options.minimumSimilarLength, key.count - 2)...(key.count + 2) {
                for pattern in byLength[length] ?? [] {
                    guard let score = score(key, sound, against: pattern), score > (best?.score ?? 0) else {
                        continue
                    }
                    best = (end, pattern.entry, score)
                }
            }
        }
        return best.map { ($0.end, $0.entry) }
    }

    /// How well a run matches a pattern, or `nil` when it is not close enough to replace.
    private func score(_ key: String, _ sound: String, against pattern: Pattern) -> Double? {
        guard sound.first == pattern.sound.first else { return nil }
        let distance = EditDistance.levenshtein(key, pattern.key)
        let longest = max(key.count, pattern.key.count)
        let spelling = 1 - Double(distance) / Double(longest)
        let soundsAlike = sound == pattern.sound && sound.count >= 3
        if soundsAlike, spelling >= options.soundAlikeSpellingSimilarity { return spelling + 1 }
        // In a short word one changed letter is already a different word.
        if spelling >= options.spellingSimilarity, longest > 5 || distance <= 1 { return spelling }
        return nil
    }

    private func isOrdinary(_ token: Token) -> Bool {
        guard !token.key.allSatisfy(\.isNumber), let lexicon else { return true }
        // The lexicon has "naive", not "naïve".
        return lexicon.contains(token.word)
            || lexicon.contains(token.word.folding(options: .diacriticInsensitive, locale: nil))
    }

    /// Whether the tokens in `range` are separated only by spaces or a hyphen, so that they can be
    /// one term. A comma or a full stop between two words keeps them apart.
    private static func isRun(_ tokens: [Token], _ range: Range<Int>, in text: String) -> Bool {
        for index in range.dropFirst() {
            let gap = text[tokens[index - 1].range.upperBound..<tokens[index].range.lowerBound]
            guard gap.allSatisfy({ $0 == " " || $0 == "-" || $0 == "\u{2011}" }) else { return false }
        }
        return true
    }

    /// The words of a text. An apostrophe inside a word belongs to it ("don't"), and a trailing
    /// possessive is left outside the range so that it survives a replacement ("Saoirse's").
    private static func tokens(of text: String) -> [Token] {
        var tokens: [Token] = []
        var index = text.startIndex
        func isWord(_ character: Character) -> Bool { character.isLetter || character.isNumber }
        func isApostrophe(_ character: Character) -> Bool { character == "'" || character == "\u{2019}" }
        while index < text.endIndex {
            guard isWord(text[index]) else {
                index = text.index(after: index)
                continue
            }
            let start = index
            var end = index
            while index < text.endIndex {
                let character = text[index]
                let next = text.index(after: index)
                if isWord(character) {
                    end = next
                } else if !(isApostrophe(character) && next < text.endIndex && isWord(text[next])) {
                    break
                }
                index = next
            }
            var word = text[start..<end]
            let possessiveEnd = end
            let possessiveKey = key(String(word))
            if word.count > 2, word.last?.lowercased() == "s",
                isApostrophe(word[word.index(word.endIndex, offsetBy: -2)])
            {
                end = text.index(end, offsetBy: -2)
                word = text[start..<end]
            }
            tokens.append(
                Token(
                    range: start..<end, key: key(String(word)),
                    word: word.lowercased().replacingOccurrences(of: "\u{2019}", with: "'"),
                    possessiveEnd: possessiveEnd, possessiveKey: possessiveKey))
        }
        return tokens
    }
}

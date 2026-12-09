// RuleFormatter.swift
// Deterministic clean-up of a raw transcript: filler removal, spoken numbers,
// whitespace, sentence capitalization and final punctuation. No model
// involved, so the output is predictable and adds no measurable latency.
//
// The speech engine may already punctuate and capitalize. Every rule here
// only adds: nothing is lower-cased, no punctuation the engine wrote is
// removed (except what was attached to a removed filler), and text that is
// already in its written form ("5 p.m.", "20%", "$5") is left as it is.

import Foundation

/// Options for `RuleFormatter`.
public struct RuleFormatterOptions: Sendable, Equatable {
    /// The language of the transcript when the payload does not carry one (a language identifier such
    /// as `en` or `pt-BR`). Fillers and number rules depend on it; `nil` applies only the rules that
    /// hold for every language.
    public var language: String?
    /// Standalone words removed from the transcript, compared case-insensitively. `nil` uses the
    /// fillers of the language (`FormatterLanguage.fillers(for:)`).
    public var fillers: Set<String>?
    /// Rewrites spoken numbers, ordinals, times, currency and percentages where the language has rules.
    public var formatNumbers: Bool
    public var capitalizeSentences: Bool
    /// Appends a full stop when the text does not end with sentence punctuation.
    public var ensureFinalPunctuation: Bool

    public init(
        language: String? = "en",
        fillers: Set<String>? = nil,
        formatNumbers: Bool = true,
        capitalizeSentences: Bool = true,
        ensureFinalPunctuation: Bool = true
    ) {
        self.language = language
        self.fillers = fillers
        self.formatNumbers = formatNumbers
        self.capitalizeSentences = capitalizeSentences
        self.ensureFinalPunctuation = ensureFinalPunctuation
    }
}

/// Rule-based transcript formatter.
public struct RuleFormatter: Sendable {
    public var options: RuleFormatterOptions

    public init(options: RuleFormatterOptions = RuleFormatterOptions()) {
        self.options = options
    }

    static let sentenceEnders: Set<Character> = [".", "!", "?"]
    static let trailingPunctuation: Set<Character> = [".", "!", "?", ",", ";", ":"]
    static let openers: Set<Character> = ["\"", "'", "(", "[", "\u{201C}", "\u{2018}"]
    static let closers: Set<Character> = ["\"", "'", ")", "]", "\u{201D}", "\u{2019}"]
    private static let quoteOpeners: Set<Character> = ["\"", "'", "\u{201C}", "\u{2018}"]
    private static let quoteClosers: Set<Character> = ["\"", "'", "\u{201D}", "\u{2019}"]
    /// Words whose full stop belongs to the word, so it does not end a sentence.
    private static let dottedWords: Set<String> = ["mr", "mrs", "ms", "dr", "prof", "vs", "etc"]

    /// Returns the formatted text. Empty or whitespace-only input yields an empty string.
    /// - Parameter language: The language of this transcript; `nil` uses `options.language`.
    public func format(_ text: String, language: String? = nil) -> String {
        format(text, language: language, allowsNumberChange: { _, _ in true })
    }

    fileprivate func format(
        _ text: String, language: String?, allowsNumberChange: (String, String) -> Bool
    ) -> String {
        let language = language ?? options.language
        let fillers = options.fillers ?? FormatterLanguage.fillers(for: language)
        var words = Self.removingFillers(fillers, from: text.split(whereSeparator: \.isWhitespace).map(String.init))
        guard !words.isEmpty else { return "" }
        // A removed filler can leave a dangling comma at the very end.
        if let last = words.last, last.last == "," { words[words.count - 1] = String(last.dropLast()) }
        let isEnglish = FormatterLanguage.primarySubtag(of: language) == "en"
        if options.formatNumbers, FormatterLanguage.hasNumberRules(for: language) {
            let rewritten = EnglishNumbers.rewriting(words)
            if rewritten != words, allowsNumberChange(words.joined(separator: " "), rewritten.joined(separator: " ")) {
                words = rewritten
            }
        }
        if options.capitalizeSentences {
            words = Self.capitalizingSentences(words, capitalizesPronounI: isEnglish)
        }
        var result = words.joined(separator: " ")
        // Closing quotes and brackets do not end a sentence; look at what precedes them.
        if options.ensureFinalPunctuation, let last = result.last(where: { !Self.closers.contains($0) }),
            last.isLetter || last.isNumber || last == "%" || last.isCurrencySymbol
        {
            result.append(".")
        }
        return result
    }

    /// Drops the tokens that are fillers. Sentence-ending punctuation attached to a removed filler
    /// moves to the word before it, unless that word already ends its sentence. A quote or bracket
    /// attached to one side of a removed filler moves to the neighbouring word, so its partner
    /// elsewhere in the text stays matched; a filler quoted or bracketed on its own goes entirely.
    private static func removingFillers(_ fillers: Set<String>, from tokens: [String]) -> [String] {
        guard !fillers.isEmpty else { return tokens }
        var words: [String] = []
        var pendingOpeners = ""
        for token in tokens {
            let bare = token.trimming { !$0.isLetter && !$0.isNumber }
            guard fillers.contains(bare.lowercased()) else {
                words.append(pendingOpeners + token)
                pendingOpeners = ""
                continue
            }
            let leading = String(token.prefix(while: openers.contains))
            var trailing = String(token.reversed().prefix(while: closers.contains).reversed())
            if !leading.isEmpty, !trailing.isEmpty {
                trailing = ""
            } else {
                pendingOpeners += leading
            }
            guard let previous = words.popLast() else { continue }
            var kept = previous
            if let ender = token.last(where: { !closers.contains($0) }), sentenceEnders.contains(ender) {
                if ending(of: previous) == .quotedSentence {
                    // "go home." already ends the sentence inside its quote.
                } else if let last = previous.last, sentenceEnders.contains(last) {
                    // The full stop of "p.m." is part of the word: a question or exclamation mark still follows it.
                    if isAbbreviation(previous), ender != "." { kept += String(ender) }
                } else {
                    kept =
                        String(previous.reversed().drop { trailingPunctuation.contains($0) }.reversed()) + String(ender)
                }
            }
            words.append(kept + trailing)
        }
        return words
    }

    /// Whether the token is a word written with its own full stops ("p.m.", "e.g.", "Dr.").
    static func isAbbreviation(_ token: String) -> Bool {
        let word = token.trimming { openers.contains($0) || closers.contains($0) }
        guard word.last == "." else { return false }
        let body = word.dropLast()
        if dottedWords.contains(body.lowercased()) { return true }
        // Initials and short parts only: "u.s.a." and "Ph.D." are words, "report.pdf." is a file name ending a sentence.
        let parts = body.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count > 1 && parts.allSatisfy { (1...2).contains($0.count) && $0.allSatisfy(\.isLetter) }
    }

    /// How a token leaves the sentence it is in.
    private enum Ending {
        case none
        /// Sentence punctuation is the last character.
        case sentence
        /// Sentence punctuation followed by a closing quote: a quoted sentence.
        case quotedSentence
    }

    private static func ending(of token: String) -> Ending {
        guard let last = token.last else { return .none }
        if sentenceEnders.contains(last) {
            // "wait.." trails off and "p.m." is a word; neither ends the sentence.
            return isAbbreviation(token) || token.hasSuffix("..") ? .none : .sentence
        }
        guard quoteClosers.contains(last) else { return .none }
        let inner = token.reversed().drop { closers.contains($0) }
        return inner.first.map(sentenceEnders.contains) == true ? .quotedSentence : .none
    }

    /// Capitalizes the first letter of each sentence. A sentence starts at the beginning of the text
    /// and after a word that ends in sentence punctuation, so `report.pdf`, `3.5` and `(right?) and`
    /// are left alone. After a quoted sentence the next one starts only when it is quoted as well
    /// (`"Stop!" "Go on."` but `"why?" then left`). Only opening quotes and brackets may precede the
    /// capitalized letter, so `/usr/bin` is left alone too.
    private static func capitalizingSentences(_ tokens: [String], capitalizesPronounI: Bool) -> [String] {
        var output: [String] = []
        var previous = Ending.sentence
        for token in tokens {
            var token = token
            let startsQuoted = token.first.map(quoteOpeners.contains) == true
            if previous == .sentence || (previous == .quotedSentence && startsQuoted) {
                token = capitalizingFirstLetter(token)
            } else if capitalizesPronounI {
                let bare = token.trimming { !$0.isLetter && !$0.isNumber }
                if bare == "i" || bare.hasPrefix("i'") || bare.hasPrefix("i\u{2019}") {
                    token = capitalizingFirstLetter(token)
                }
            }
            previous = ending(of: token)
            output.append(token)
        }
        return output
    }

    private static func capitalizingFirstLetter(_ token: String) -> String {
        guard let index = token.firstIndex(where: { !openers.contains($0) }), token[index].isLetter else {
            return token
        }
        return String(token[..<index]) + token[index].uppercased() + token[token.index(after: index)...]
    }
}

extension StringProtocol {
    /// The string without the leading and trailing characters that satisfy `predicate`.
    func trimming(while predicate: (Character) -> Bool) -> String {
        guard let first = firstIndex(where: { !predicate($0) }),
            let last = lastIndex(where: { !predicate($0) })
        else { return "" }
        return String(self[first...last])
    }
}

/// Pipeline stage that applies `RuleFormatter` to the payload text, in the payload's language when it has one.
public struct RuleFormatterStage: Stage {
    public let id = "rule-formatter"
    public let formatter: RuleFormatter
    private let dictionary: (any DictionaryStore)?

    public init(formatter: RuleFormatter = RuleFormatter(), dictionary: (any DictionaryStore)? = nil) {
        self.formatter = formatter
        self.dictionary = dictionary
    }

    public func process(_ payload: PipelinePayload) async throws -> PipelinePayload {
        guard !payload.hasVerbatimText else { return payload }
        var payload = payload
        payload.text = formatter.format(
            payload.text, language: payload.language, allowsNumberChange: preservesDictionary)
        return payload
    }

    private func preservesDictionary(_ original: String, _ rewritten: String) -> Bool {
        guard let dictionary else { return true }
        guard let entries = try? dictionary.allEntries() else { return false }
        guard !entries.isEmpty else { return true }
        let spoken = VocabularyMatcher(entries: entries)
        let spellings = entries.flatMap { [$0.term, $0.written] + $0.aliases }
        let written = VocabularyMatcher(entries: spellings.map { DictionaryEntry(term: $0) }, lexicon: nil)
        for matcher in [spoken, written] {
            guard
                matcher.apply(to: original, reportingUnchangedMatches: true).replacements
                    == matcher.apply(to: rewritten, reportingUnchangedMatches: true).replacements
            else { return false }
        }
        let literalSpellings = spellings.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty && !VocabularyMatcher.isMatchable($0) }
        return literalSpellings.allSatisfy {
            original.lowercased().components(separatedBy: $0).count
                == rewritten.lowercased().components(separatedBy: $0).count
        }
    }
}

// RuleFormatter.swift
// Deterministic clean-up of a raw transcript: filler removal, whitespace,
// sentence capitalization and final punctuation. No model involved, so the
// output is predictable and adds no measurable latency.

/// Options for `RuleFormatter`.
public struct RuleFormatterOptions: Sendable, Equatable {
    /// Standalone words removed from the transcript, compared case-insensitively.
    public var fillers: Set<String>
    public var capitalizeSentences: Bool
    /// Appends a full stop when the text does not end with sentence punctuation.
    public var ensureFinalPunctuation: Bool

    public init(
        fillers: Set<String> = ["um", "uh", "uhm", "erm", "hmm"],
        capitalizeSentences: Bool = true,
        ensureFinalPunctuation: Bool = true
    ) {
        self.fillers = fillers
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

    private static let sentenceEnders: Set<Character> = [".", "!", "?"]
    private static let trailingPunctuation: Set<Character> = [".", "!", "?", ",", ";", ":"]
    private static let openers: Set<Character> = ["\"", "'", "(", "[", "\u{201C}", "\u{2018}"]
    private static let closers: Set<Character> = ["\"", "'", ")", "]", "\u{201D}", "\u{2019}"]

    /// Returns the formatted text. Empty or whitespace-only input yields an empty string.
    public func format(_ text: String) -> String {
        var words: [String] = []
        for token in text.split(whereSeparator: \.isWhitespace) {
            let bare = String(token).trimming { !$0.isLetter && !$0.isNumber }
            guard options.fillers.contains(bare.lowercased()) else {
                words.append(String(token))
                continue
            }
            // Keep sentence-ending punctuation that was attached to a removed filler,
            // unless the previous word already ends its sentence.
            if let ender = token.last, Self.sentenceEnders.contains(ender), let previous = words.popLast() {
                if let last = previous.last, Self.sentenceEnders.contains(last) {
                    words.append(previous)
                } else {
                    let stripped = previous.reversed().drop { Self.trailingPunctuation.contains($0) }.reversed()
                    words.append(String(stripped) + String(ender))
                }
            }
        }
        guard !words.isEmpty else { return "" }
        // A removed filler can leave a dangling comma at the very start or end.
        if let last = words.last, last.last == "," { words[words.count - 1] = String(last.dropLast()) }

        var result = words.joined(separator: " ")
        if options.capitalizeSentences { result = Self.capitalizingSentences(result) }
        // Closing quotes and brackets do not end a sentence; look at what precedes them.
        if options.ensureFinalPunctuation,
            let last = result.last(where: { !Self.closers.contains($0) }), last.isLetter || last.isNumber
        {
            result.append(".")
        }
        return result
    }

    /// Capitalizes the first letter of each sentence. A sentence starts at the beginning of the
    /// text and after sentence punctuation directly followed by whitespace, so `report.pdf`,
    /// `3.5` and `(right?) and` are left alone. Only opening quotes and brackets may precede the
    /// capitalized letter, so `/usr/bin` is left alone too.
    private static func capitalizingSentences(_ text: String) -> String {
        var output = ""
        var atSentenceStart = true
        var afterEnder = false
        for character in text {
            if atSentenceStart, character.isLetter {
                output.append(contentsOf: String(character).uppercased())
                atSentenceStart = false
                continue
            }
            if character.isWhitespace {
                if afterEnder { atSentenceStart = true }
            } else if !(atSentenceStart && openers.contains(character)) {
                atSentenceStart = false
            }
            afterEnder = sentenceEnders.contains(character)
            output.append(character)
        }
        return output
    }
}

extension String {
    /// The string without the leading and trailing characters that satisfy `predicate`.
    func trimming(while predicate: (Character) -> Bool) -> String {
        guard let first = firstIndex(where: { !predicate($0) }),
            let last = lastIndex(where: { !predicate($0) })
        else { return "" }
        return String(self[first...last])
    }
}

/// Pipeline stage that applies `RuleFormatter` to the payload text.
public struct RuleFormatterStage: Stage {
    public let id = "rule-formatter"
    public let formatter: RuleFormatter

    public init(formatter: RuleFormatter = RuleFormatter()) {
        self.formatter = formatter
    }

    public func process(_ payload: PipelinePayload) async throws -> PipelinePayload {
        var payload = payload
        payload.text = formatter.format(payload.text)
        return payload
    }
}

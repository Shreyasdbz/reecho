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

    /// Returns the formatted text. Empty or whitespace-only input yields an empty string.
    public func format(_ text: String) -> String {
        var words: [String] = []
        for token in text.split(whereSeparator: \.isWhitespace) {
            let bare = String(token).trimming { !$0.isLetter && !$0.isNumber }
            guard options.fillers.contains(bare.lowercased()) else {
                words.append(String(token))
                continue
            }
            // Keep sentence-ending punctuation that was attached to a removed filler.
            if let last = token.last, Self.sentenceEnders.contains(last), let previous = words.popLast() {
                let stripped = String(previous.reversed().drop { Self.trailingPunctuation.contains($0) }.reversed())
                words.append(stripped + String(last))
            }
        }
        guard !words.isEmpty else { return "" }
        // A removed filler can leave a dangling comma at the very start or end.
        if let last = words.last, last.last == "," { words[words.count - 1] = String(last.dropLast()) }

        var result = words.joined(separator: " ")
        if options.capitalizeSentences { result = Self.capitalizingSentences(result) }
        if options.ensureFinalPunctuation, let last = result.last, !Self.trailingPunctuation.contains(last),
            last.isLetter || last.isNumber
        {
            result.append(".")
        }
        return result
    }

    private static func capitalizingSentences(_ text: String) -> String {
        var output = ""
        var atSentenceStart = true
        for character in text {
            if atSentenceStart, character.isLetter {
                output.append(contentsOf: String(character).uppercased())
                atSentenceStart = false
            } else {
                output.append(character)
                if sentenceEnders.contains(character) {
                    atSentenceStart = true
                } else if !character.isWhitespace {
                    atSentenceStart = false
                }
            }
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

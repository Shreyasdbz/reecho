// EnglishNumbers.swift
// Rewrites spoken English numbers into their written form: cardinals,
// ordinals, decimals, percentages, currency, clock times, years and phone numbers.
// Context distinguishes years and phone numbers from ambiguous digit sequences.

/// Number rules for English transcripts.
enum EnglishNumbers {
    private static let units: [String: Int] = [
        "zero": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
    ]
    private static let teens: [String: Int] = [
        "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16,
        "seventeen": 17, "eighteen": 18, "nineteen": 19,
    ]
    private static let tens: [String: Int] = [
        "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90,
    ]
    private static let scales: [String: Int] = [
        "thousand": 1_000, "million": 1_000_000, "billion": 1_000_000_000, "trillion": 1_000_000_000_000,
    ]
    private static let unitOrdinals: [String: Int] = [
        "first": 1, "second": 2, "third": 3, "fourth": 4, "fifth": 5, "sixth": 6, "seventh": 7, "eighth": 8,
        "ninth": 9,
    ]
    private static let roundOrdinals: [String: Int] = [
        "tenth": 10, "eleventh": 11, "twelfth": 12, "thirteenth": 13, "fourteenth": 14, "fifteenth": 15,
        "sixteenth": 16, "seventeenth": 17, "eighteenth": 18, "nineteenth": 19, "twentieth": 20, "thirtieth": 30,
        "fortieth": 40, "fiftieth": 50, "sixtieth": 60, "seventieth": 70, "eightieth": 80, "ninetieth": 90,
    ]
    private static let currencies: [String: String] = ["dollar": "$", "dollars": "$", "euro": "€", "euros": "€"]

    private static func isNumberWord(_ word: String) -> Bool {
        units[word] != nil || teens[word] != nil || tens[word] != nil || scales[word] != nil || word == "hundred"
    }

    private static let scaleOrdinals: [String: String] = [
        "hundredth": "hundred", "thousandth": "thousand", "millionth": "million",
    ]

    private static func isOrdinalWord(_ word: String) -> Bool {
        unitOrdinals[word] != nil || roundOrdinals[word] != nil || scaleOrdinals[word] != nil
    }

    /// One word of the transcript. A hyphenated number ("twenty-five") is several words of one token.
    private struct Word {
        var text: String
        var token: Int
        /// Whether a phrase may run on from the previous word: same token, or no punctuation between them.
        var joinsPrevious: Bool
        var hyphenated: Bool
    }

    /// A token split into the punctuation around it and what is between.
    private struct Token {
        var raw: String
        var lead: String
        var core: String
        var trail: String

        init(_ raw: String) {
            self.raw = raw
            let start = raw.firstIndex { !RuleFormatter.openers.contains($0) } ?? raw.endIndex
            let rest = raw[start...]
            let end =
                rest.lastIndex {
                    !RuleFormatter.trailingPunctuation.contains($0) && !RuleFormatter.closers.contains($0)
                }
                .map { rest.index(after: $0) } ?? rest.startIndex
            lead = String(raw[..<start])
            core = String(rest[..<end])
            trail = String(rest[end...])
        }
    }

    /// What the rules decided about the words starting at one position.
    private enum Match {
        /// Replace the words up to `end` with `text`.
        case replace(text: String, end: Int)
        /// Keep the words up to `end` as spoken and do not look inside them.
        case keep(end: Int)
    }

    /// A number read from the transcript.
    private struct Number {
        /// The number in digits, without unit.
        var text: String
        var value: Int?
        /// Index after the last word of the number.
        var end: Int
        var wasDigits = false
        /// A single word below ten, which is kept as a word unless a unit follows.
        var isSmallWord = false
        /// Whole, with no "million"-style word in `text`: cents can be attached.
        var isPlainInteger = false
    }

    /// Returns `tokens` with number phrases rewritten. Tokens are whitespace-separated words with their punctuation.
    static func rewriting(_ tokens: [String]) -> [String] {
        let parsed = tokens.map(Token.init)
        let protected = quotedTokens(in: parsed)
        var words: [Word] = []
        for (index, token) in parsed.enumerated() {
            let joins =
                index > 0 && !protected[index - 1] && !protected[index]
                && parsed[index - 1].trail.isEmpty && token.lead.isEmpty
            let lowered = protected[index] ? "" : token.core.lowercased()
            let parts = lowered.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
            if parts.count > 1, parts.allSatisfy({ isNumberWord($0) || isOrdinalWord($0) }) {
                for (offset, part) in parts.enumerated() {
                    words.append(
                        Word(text: part, token: index, joinsPrevious: offset > 0 || joins, hyphenated: offset > 0))
                }
            } else {
                words.append(Word(text: lowered, token: index, joinsPrevious: joins, hyphenated: false))
            }
        }

        var output: [String] = []
        var position = 0
        while position < words.count {
            let first = words[position].token
            var end = position + 1
            var replacement: String?
            switch time(in: words, tokens: parsed, at: position) ?? digitString(in: words, at: position)
                ?? year(in: words, at: position) ?? number(in: words, at: position)
            {
            case .replace(let text, let matchEnd)?:
                end = matchEnd
                replacement = text
            case .keep(let matchEnd)?:
                end = matchEnd
            case nil:
                break
            }
            // A phrase covers whole tokens.
            while end < words.count, words[end].token == words[end - 1].token { end += 1 }
            let last = words[end - 1].token
            if let replacement {
                // "5 p.m." is two tokens again, so the rules after this one see words.
                let written = parsed[first].lead + replacement + parsed[last].trail
                output.append(contentsOf: written.split(separator: " ").map(String.init))
            } else {
                output.append(contentsOf: parsed[first...last].map(\.raw))
            }
            position = end
        }
        return output
    }

    /// The word at `index` when it continues the phrase before it.
    private static func next(_ words: [Word], _ index: Int) -> String? {
        index < words.count && words[index].joinsPrevious ? words[index].text : nil
    }

    private static func quotedTokens(in tokens: [Token]) -> [Bool] {
        let closers: [Character: Character] = ["\"": "\"", "'": "'", "“": "”", "‘": "’", "«": "»", "`": "`"]
        var expected: [(mark: Character, token: Int)] = []
        var boundaries = [Int](repeating: 0, count: tokens.count + 1)
        for (offset, token) in tokens.enumerated() {
            for index in token.raw.indices {
                let mark = token.raw[index]
                var canOpen = true
                var canClose = true
                if mark == "'" || mark == "’" {
                    let before = index == token.raw.startIndex ? nil : token.raw[token.raw.index(before: index)]
                    let after = token.raw.index(after: index)
                    let following = after == token.raw.endIndex ? nil : token.raw[after]
                    if before?.isLetter == true && following?.isLetter == true { continue }
                    canOpen = before?.isLetter != true && before?.isNumber != true
                    canClose = following?.isLetter != true && following?.isNumber != true
                    if following?.isNumber == true, expected.last?.mark == mark {
                        let digits = token.raw[after...].prefix(while: \.isASCIIDigit)
                        if digits.count == 2, token.raw[digits.endIndex...].first?.lowercased() == "s" {
                            canOpen = false
                        }
                    }
                }
                if canClose, let opening = expected.lastIndex(where: { $0.mark == mark }) {
                    boundaries[expected[opening].token] += 1
                    boundaries[offset + 1] -= 1
                    expected.removeSubrange(opening...)
                } else if canOpen, let closer = closers[mark] {
                    expected.append((closer, offset))
                }
            }
        }
        for opening in expected where opening.mark != "'" {
            boundaries[opening.token] += 1
            boundaries[opening.token + 1] -= 1
        }
        var depth = 0
        return tokens.indices.map {
            depth += boundaries[$0]
            return depth > 0
        }
    }

    // MARK: Contextual digit strings

    private static func digitString(in words: [Word], at start: Int) -> Match? {
        guard start > 0, words[start].joinsPrevious else { return nil }
        let before = words[start - 1].text
        let prior = start > 1 && words[start - 1].joinsPrevious ? words[start - 2].text : ""
        let qualifier = start > 2 && words[start - 2].joinsPrevious ? words[start - 3].text : ""
        let numberCue = before == "is" && prior == "number"
        let textCue = before == "text"
        let phoneCue =
            ["call", "dial", "phone", "fax"].contains(before)
            || (numberCue && ["phone", "cell", "mobile", "telephone", "fax"].contains(qualifier))
            || (before == "at" && ["me", "us"].contains(prior))
        guard numberCue || phoneCue || textCue else { return nil }
        var end = start
        var digits = ""
        var hasSpokenDigit = false
        while let word = next(words, end) {
            if let digit = units[word] ?? (word == "oh" ? 0 : nil) {
                digits += String(digit)
                hasSpokenDigit = true
            } else if !word.isEmpty, word.allSatisfy(\.isASCIIDigit) {
                digits += word
            } else {
                break
            }
            end += 1
        }
        guard hasSpokenDigit, end - start > 1 else { return nil }
        let nationalLength = digits.count == 10 || (digits.count == 11 && digits.first == "1")
        guard ((numberCue || phoneCue) && nationalLength) || (phoneCue && digits.count == 7) else {
            guard numberCue || textCue else { return nil }
            if let following = next(words, end),
                isNumberWord(following) || isOrdinalWord(following) || following == "point"
            {
                return nil
            }
            return .replace(text: digits, end: end)
        }
        let local = "\(digits.suffix(7).prefix(3))-\(digits.suffix(4))"
        let national = digits.count == 7 ? local : "(\(digits.suffix(10).prefix(3))) \(local)"
        return .replace(text: digits.count == 11 ? "+1 \(national)" : national, end: end)
    }

    private static func year(in words: [Word], at start: Int) -> Match? {
        guard start > 0, words[start].joinsPrevious,
            ["in", "since", "during", "year"].contains(words[start - 1].text)
        else { return nil }
        let first = words[start].text
        guard let century = teens[first] ?? (first == "twenty" ? 20 : nil),
            let second = next(words, start + 1)
        else { return nil }
        var end = start + 2
        let suffix: Int
        if second == "oh", let value = next(words, end).flatMap({ units[$0] }), value > 0 {
            suffix = value
            end += 1
        } else if let value = teens[second] {
            suffix = value
        } else if let ten = tens[second] {
            let unit = next(words, end).flatMap { units[$0] }.flatMap { $0 > 0 ? $0 : nil }
            suffix = ten + (unit ?? 0)
            if unit != nil { end += 1 }
        } else {
            return nil
        }
        if let following = next(words, end),
            !["and", "or", "to", "through", "for", "when", "after", "before", "at", "with", "as", "by"].contains(
                following)
        {
            return nil
        }
        return .replace(text: String(century * 100 + suffix), end: end)
    }

    // MARK: Numbers

    private static func number(in words: [Word], at start: Int) -> Match? {
        guard let number = readNumber(in: words, at: start) else { return nil }
        guard let text = number.text.isEmpty ? nil : number.text else { return .keep(end: number.end) }
        var end = number.end
        if next(words, end) == "percent" { return .replace(text: text + "%", end: end + 1) }
        if next(words, end) == "per", next(words, end + 1) == "cent" {
            return .replace(text: text + "%", end: end + 2)
        }
        if let symbol = next(words, end).flatMap({ currencies[$0] }) {
            // "3.5 dollars" could be $3.50 or a rounded figure; an amount is written only when it is whole or has cents.
            let fraction = text.split(separator: ".", omittingEmptySubsequences: false).dropFirst().first
            guard text.contains(" ") || fraction == nil || fraction?.count == 2 else { return .keep(end: end + 1) }
            end += 1
            if number.isPlainInteger, next(words, end) == "and",
                let cents = readNumber(in: words, at: end + 1, continuing: true), let value = cents.value, value < 100,
                // "fifty cent coins" names a coin, not an amount.
                next(words, cents.end) == (value == 1 ? "cent" : "cents")
            {
                return .replace(text: "\(symbol)\(text).\(value < 10 ? "0" : "")\(value)", end: cents.end + 1)
            }
            return .replace(text: symbol + text, end: end)
        }
        if number.wasDigits || number.isSmallWord { return nil }
        return .replace(text: text, end: end)
    }

    /// Reads the number that starts at `start`: a digit token, or a run of number words with an optional
    /// ordinal ending or decimal part. An empty `text` means the run is there but reads more than one way.
    /// - Parameter continuing: The number is inside a phrase, so its first word must join the word before it.
    private static func readNumber(in words: [Word], at start: Int, continuing: Bool = false) -> Number? {
        guard start < words.count, !continuing || words[start].joinsPrevious else { return nil }
        let first = words[start].text
        if isDigits(first) {
            return Number(
                text: first, value: Int(first), end: start + 1, wasDigits: true, isPlainInteger: Int(first) != nil)
        }
        var run: [String] = []
        var end = start
        while end < words.count, end == start || words[end].joinsPrevious {
            let word = words[end].text
            if isNumberWord(word) {
                run.append(word)
            } else if word == "and", let previous = run.last, previous == "hundred" || scales[previous] != nil,
                let following = next(words, end + 1),
                units[following] != nil || teens[following] != nil
                    || tens[following] != nil || isOrdinalWord(following)
            {
                run.append(word)
            } else {
                break
            }
            end += 1
        }
        let ambiguous = Number(text: "", end: end)

        if let ordinal = next(words, end) ?? (run.isEmpty ? first : nil), isOrdinalWord(ordinal) {
            let ordinalEnd = run.isEmpty ? start + 1 : end + 1
            // "twenty second" is the 22nd or 20 seconds. The hyphenated form is an ordinal ("the twenty-second
            // floor") unless an indefinite article makes it a duration ("a twenty-second clip").
            let article = start > 0 ? words[start - 1].text : ""
            if ordinal == "second", !run.isEmpty, !words[end].hyphenated || article == "a" || article == "an" {
                return Number(text: "", end: ordinalEnd)
            }
            guard let value = ordinalValue(run: run, ordinal: ordinal) else {
                return run.isEmpty ? nil : Number(text: "", end: ordinalEnd)
            }
            guard value >= 10 else { return nil }
            return Number(text: "\(value)\(ordinalSuffix(value))", end: ordinalEnd)
        }
        guard !run.isEmpty else { return nil }

        // "two point five" and "two point five million".
        if next(words, end) == "point", let whole = cardinal(run) {
            var digits = ""
            var cursor = end + 1
            while let digit = next(words, cursor).flatMap({ units[$0] }) {
                digits += String(digit)
                cursor += 1
            }
            if !digits.isEmpty {
                var text = "\(whole).\(digits)"
                if let scale = next(words, cursor), let size = scales[scale], size >= 1_000_000, whole < 1_000 {
                    text += " " + scale
                    cursor += 1
                }
                if let following = next(words, cursor), isNumberWord(following) {
                    return Number(text: "", end: cursor + 1)
                }
                return Number(text: text, end: cursor)
            }
        }

        // "three million" reads better than 3,000,000; anything longer is written out in digits.
        if run.count >= 2, let scale = run.last, let size = scales[scale], size >= 1_000_000,
            let count = group(Array(run.dropLast())), count > 0
        {
            return Number(text: "\(count) \(scale)", value: count * size, end: end)
        }
        guard let value = cardinal(run) else { return ambiguous }
        return Number(
            text: grouped(value), value: value, end: end, isSmallWord: run.count == 1 && value < 10,
            isPlainInteger: true)
    }

    private static func isDigits(_ word: String) -> Bool {
        let parts = word.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count <= 2 && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isASCIIDigit) }
    }

    /// The value of number words that form exactly one cardinal, or `nil`.
    private static func cardinal(_ run: [String]) -> Int? {
        var total = 0
        var remaining = run[...]
        var lastScale = Int.max
        while !remaining.isEmpty {
            if remaining.first == "and" {
                guard total > 0 else { return nil }
                remaining = remaining.dropFirst()
            }
            let scaleIndex = remaining.firstIndex { scales[$0] != nil }
            let groupWords = Array(remaining[..<(scaleIndex ?? remaining.endIndex)])
            let isStandaloneGroup = remaining.startIndex == run.startIndex && scaleIndex == nil
            guard let value = group(groupWords, allowsTeenHundreds: isStandaloneGroup) else { return nil }
            guard let scaleIndex, let scale = scales[remaining[scaleIndex]] else {
                // "zero" is a number only on its own.
                guard value > 0 || run.count == 1 else { return nil }
                return total + value
            }
            guard scale < lastScale, value > 0 else { return nil }
            total += value * scale
            lastScale = scale
            remaining = remaining[(scaleIndex + 1)...]
        }
        return total
    }

    /// Reads one group, allowing "fourteen hundred" only when there is no surrounding scale.
    private static func group(_ words: [String], allowsTeenHundreds: Bool = false) -> Int? {
        var words = words[...]
        var value = 0
        if words.count >= 2, let first = words.first,
            let hundreds = units[first] ?? (allowsTeenHundreds ? teens[first] : nil), hundreds > 0,
            words[words.startIndex + 1] == "hundred"
        {
            value = hundreds * 100
            words = words.dropFirst(2)
            if words.isEmpty { return value }
            if words.first == "and" { words = words.dropFirst() }
        }
        switch words.count {
        case 1:
            guard let word = words.first, let small = units[word] ?? teens[word] ?? tens[word] else { return nil }
            // "one hundred zero" is not a number.
            guard small > 0 || value == 0 else { return nil }
            return value + small
        case 2:
            guard let ten = words.first.flatMap({ tens[$0] }), let unit = words.last.flatMap({ units[$0] }), unit > 0
            else { return nil }
            return value + ten + unit
        default:
            return nil
        }
    }

    private static func ordinalValue(run: [String], ordinal: String) -> Int? {
        if run.isEmpty { return unitOrdinals[ordinal] ?? roundOrdinals[ordinal] }
        // "one hundredth" is "one hundred" with an ordinal ending.
        if let scale = scaleOrdinals[ordinal] { return cardinal(run + [scale]) }
        let run = run.last == "and" ? Array(run.dropLast()) : run
        guard let base = cardinal(run), let last = run.last else { return nil }
        if let unit = unitOrdinals[ordinal] {
            // "twenty first", "one hundred first": the unit fills an empty last place.
            guard tens[last] != nil || last == "hundred" || scales[last] != nil else { return nil }
            return base + unit
        }
        guard let round = roundOrdinals[ordinal], last == "hundred" || scales[last] != nil else { return nil }
        return base + round
    }

    private static func ordinalSuffix(_ value: Int) -> String {
        if (11...13).contains(value % 100) { return "th" }
        return switch value % 10 {
        case 1: "st"
        case 2: "nd"
        case 3: "rd"
        default: "th"
        }
    }

    /// Digits with thousands separators from 10,000 up; four digits stay plain, as years are.
    private static func grouped(_ value: Int) -> String {
        let digits = String(value)
        guard digits.count > 4 else { return digits }
        var result = ""
        for (offset, digit) in digits.enumerated() {
            if offset > 0, (digits.count - offset) % 3 == 0 { result.append(",") }
            result.append(digit)
        }
        return result
    }

    // MARK: Clock times

    /// "five thirty p m", "5 pm", "five o'clock": an hour from 1 to 12 that is marked as a time by what follows.
    private static func time(in words: [Word], tokens: [Token], at start: Int) -> Match? {
        let first = words[start].text
        var hour = units[first] ?? teens[first]
        var minutes: String?
        var hourWasDigits = false
        if hour == nil {
            let parts = first.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count <= 2, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isASCIIDigit) }) else {
                return nil
            }
            hour = Int(parts[0])
            hourWasDigits = true
            if parts.count == 2 {
                guard parts[1].count == 2, let minute = Int(parts[1]), minute < 60 else { return nil }
                minutes = String(parts[1])
            }
        }
        guard let hour, (1...12).contains(hour) else { return nil }
        var cursor = start + 1
        if next(words, cursor) == "o'clock" || next(words, cursor) == "o\u{2019}clock" {
            return hourWasDigits ? .keep(end: cursor + 1) : .replace(text: "\(hour) o'clock", end: cursor + 1)
        }
        var spokenMinutes = false
        if minutes == nil, let word = next(words, cursor) {
            if word == "oh", let unit = next(words, cursor + 1).flatMap({ units[$0] }), unit > 0 {
                minutes = "0\(unit)"
                cursor += 2
            } else if let teen = teens[word] {
                minutes = String(teen)
                cursor += 1
            } else if let ten = tens[word], ten < 60 {
                cursor += 1
                let unit = next(words, cursor).flatMap { units[$0] }.flatMap { $0 > 0 ? $0 : nil }
                if unit != nil { cursor += 1 }
                minutes = String(ten + (unit ?? 0))
            }
            spokenMinutes = minutes != nil
        }
        guard let word = next(words, cursor) else { return nil }
        let clock = minutes.map { "\(hour):\($0)" } ?? "\(hour)"
        let token = tokens[words[cursor].token]
        if word == "am" || word == "pm" { return .replace(text: "\(clock) \(word.uppercased())", end: cursor + 1) }
        if word == "a" || word == "p", next(words, cursor + 1) == "m" {
            return .replace(text: "\(clock) \(word.uppercased())M", end: cursor + 2)
        }
        if word == "a.m" || word == "p.m", token.trail.first == "." {
            // The engine wrote the dotted form; it is kept as written.
            guard !hourWasDigits || spokenMinutes else { return .keep(end: cursor + 1) }
            return .replace(text: "\(clock) \(token.core)", end: cursor + 1)
        }
        return nil
    }
}

extension Character {
    fileprivate var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}

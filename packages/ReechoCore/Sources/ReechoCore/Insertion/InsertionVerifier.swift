// InsertionVerifier.swift
// Decides from the target's text before and after an attempt whether the text
// went in. Apps normalise what they are given (line endings, smart quotes,
// autocorrection), so only "nothing changed" counts as a failure.

/// What the target's own text says about an attempt.
public enum InsertionVerdict: Sendable, Equatable {
    /// The text is where it was meant to go.
    case confirmed
    /// The target's text changed, but not to what was expected; the app transformed the input.
    case changed
    /// The target's text is the same as before: nothing was inserted.
    case unchanged
    /// The target does not expose its text.
    case unverifiable
}

public enum InsertionVerifier {
    /// - Parameters:
    ///   - text: The text that was inserted.
    ///   - before: The focused element's text before the attempt.
    ///   - after: The focused element's text after it.
    public static func verdict(inserting text: String, before: FocusedText?, after: FocusedText?) -> InsertionVerdict {
        guard let before, let after else { return .unverifiable }
        let old = normalized(before.value)
        let new = normalized(after.value)
        let expected = expectedValue(inserting: text, into: before).map(normalized)
        guard old != new else {
            // Replacing a selection with the same text leaves the value as it was; the caret moving
            // off the selection is then the only sign that the text went in.
            let replacedSelection = expected == old && before.selection?.isEmpty == false
            let caretMoved = after.selection != nil && after.selection != before.selection
            return replacedSelection && caretMoved ? .confirmed : .unchanged
        }
        let inserted = normalized(text)
        if expected == new { return .confirmed }
        return occurrences(of: inserted, in: new) > occurrences(of: inserted, in: old) ? .confirmed : .changed
    }

    /// The value the element should have once `text` has replaced the selection; `nil` when the selection is unknown.
    static func expectedValue(inserting text: String, into before: FocusedText) -> String? {
        guard let selection = before.selection else { return nil }
        let units = Array(before.value.utf16)
        guard selection.lowerBound >= 0, selection.upperBound <= units.count else { return nil }
        let result = units[..<selection.lowerBound] + Array(text.utf16) + units[selection.upperBound...]
        return String(decoding: result, as: UTF16.self)
    }

    /// Line endings as a single line feed, so that an app's own line separator does not count as a difference.
    static func normalized(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        var previousWasReturn = false
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\r", "\u{2028}", "\u{2029}":
                result.append("\n")
            case "\n":
                if !previousWasReturn { result.append("\n") }
            default:
                result.append(scalar)
            }
            previousWasReturn = scalar == "\r"
        }
        return String(result)
    }

    static func occurrences(of needle: String, in haystack: String) -> Int {
        guard !needle.isEmpty else { return 0 }
        let needle = Array(needle.unicodeScalars)
        let haystack = Array(haystack.unicodeScalars)
        guard haystack.count >= needle.count else { return 0 }
        var count = 0
        var index = 0
        while index <= haystack.count - needle.count {
            if haystack[index] == needle[0], haystack[index..<index + needle.count].elementsEqual(needle) {
                count += 1
                index += needle.count
            } else {
                index += 1
            }
        }
        return count
    }
}

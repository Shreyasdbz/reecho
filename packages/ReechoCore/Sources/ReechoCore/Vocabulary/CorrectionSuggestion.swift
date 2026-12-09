// Finds a conservative spelling suggestion in a correction supplied by the user.

import Foundation

/// Compares a saved dictation with the corrected text explicitly supplied by the user.
public enum CorrectionSuggestion {
    /// Suggests one similar-sounding spelling change, not additions, deletions, or rewrites.
    public static func entry(
        original: String, corrected: String, lexicon: any WordLexicon = EnglishLexicon()
    ) -> DictionaryEntry? {
        guard original.utf8.count <= 16_000, corrected.utf8.count <= 16_000 else { return nil }
        let before = original.split(whereSeparator: \.isWhitespace)
        let after = corrected.split(whereSeparator: \.isWhitespace)
        guard before.count == after.count else { return nil }
        var change: (old: Substring, new: Substring)?
        for (old, new) in zip(before, after) where old != new {
            guard change == nil else { return nil }
            change = (old, new)
        }
        guard let change else { return nil }
        let old = change.old.trimmingCharacters(in: .punctuationCharacters)
        let new = change.new.trimmingCharacters(in: .punctuationCharacters)
        let from = old.lowercased()
        let to = new.lowercased()
        guard from != to, (4...DictionaryEntry.maximumLength).contains(from.count),
            (4...DictionaryEntry.maximumLength).contains(to.count),
            from.utf8.allSatisfy(isLatinLetter), to.utf8.allSatisfy(isLatinLetter),
            !lexicon.contains(from), PhoneticKey.key(from) == PhoneticKey.key(to),
            EditDistance.similarity(from, to) >= 0.5,
            change.old.replacingOccurrences(of: old, with: "") == change.new.replacingOccurrences(of: new, with: "")
        else { return nil }
        return DictionaryEntry(term: new, aliases: [old])
    }

    private static func isLatinLetter(_ byte: UInt8) -> Bool { (97...122).contains(byte) }
}

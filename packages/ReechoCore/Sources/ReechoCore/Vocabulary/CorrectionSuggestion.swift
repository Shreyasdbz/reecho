// Finds a conservative spelling suggestion in a correction supplied by the user.

import Foundation

/// Compares a saved dictation with the corrected text explicitly supplied by the user.
public enum CorrectionSuggestion {
    /// The current dictionary rule that takes precedence over a suggested spelling.
    public static func conflict(for suggestion: DictionaryEntry, in entries: [DictionaryEntry]) -> DictionaryEntry? {
        guard let alias = suggestion.aliases.first else { return nil }
        let key = VocabularyMatcher.key(alias)
        let owner =
            entries.first { claims($0.term, key: key) }
            ?? entries.first { $0.aliases.contains { claims($0, key: key) } }
        return owner.flatMap { DictionaryEntry.folded($0.term) == DictionaryEntry.folded(suggestion.term) ? nil : $0 }
    }

    /// The entries to save after the user confirms a correction and any displayed conflict.
    public static func updates(for suggestion: DictionaryEntry, in entries: [DictionaryEntry]) -> [DictionaryEntry] {
        guard let alias = suggestion.aliases.first else { return [suggestion] }
        let key = VocabularyMatcher.key(alias)
        if var owner = entries.first(where: { claims($0.term, key: key) }),
            DictionaryEntry.folded(owner.term) != DictionaryEntry.folded(suggestion.term)
        {
            owner.replacement = suggestion.term
            return [owner]
        }

        var destination =
            entries.first { DictionaryEntry.folded($0.term) == DictionaryEntry.folded(suggestion.term) }
            ?? suggestion
        if !destination.aliases.contains(where: { claims($0, key: key) }) {
            destination.aliases.append(alias)
        }
        guard conflict(for: suggestion, in: entries) != nil else { return [destination] }
        return [destination]
            + entries.compactMap { entry in
                guard DictionaryEntry.folded(entry.term) != DictionaryEntry.folded(suggestion.term) else { return nil }
                var updated = entry
                updated.aliases.removeAll { claims($0, key: key) }
                return updated.aliases == entry.aliases ? nil : updated
            }
    }

    private static func claims(_ spelling: String, key: String) -> Bool {
        VocabularyMatcher.isMatchable(spelling) && VocabularyMatcher.key(spelling) == key
    }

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
        var old = change.old.trimmingCharacters(in: .punctuationCharacters)
        var new = change.new.trimmingCharacters(in: .punctuationCharacters)
        let suffix = old.suffix(2)
        if ["'s", "’s"].contains(suffix.lowercased()), new.hasSuffix(suffix) {
            old.removeLast(2)
            new.removeLast(2)
        }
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

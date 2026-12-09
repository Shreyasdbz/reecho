// Finds a conservative spelling suggestion in a correction supplied by the user.

import Foundation

/// Compares a saved dictation with the corrected text explicitly supplied by the user.
public enum CorrectionSuggestion {
    /// The current dictionary rule that takes precedence over a suggested spelling.
    public static func conflict(for suggestion: DictionaryEntry, in entries: [DictionaryEntry]) -> DictionaryEntry? {
        guard let alias = suggestion.aliases.first else { return nil }
        let key = VocabularyMatcher.key(alias)
        return owner(of: key, in: entries).flatMap {
            DictionaryEntry.folded($0.term) == DictionaryEntry.folded(suggestion.term) ? nil : $0
        }
    }

    /// The dictionary edits needed to apply one explicitly confirmed correction.
    public struct Updates {
        public var saves: [DictionaryEntry]
        public var removals: [DictionaryEntry.ID]
    }

    /// Plans an explicit replacement without redirecting any other aliases.
    public static func updates(for suggestion: DictionaryEntry, in entries: [DictionaryEntry]) -> Updates? {
        guard let alias = suggestion.aliases.first else { return Updates(saves: [suggestion], removals: []) }
        let key = VocabularyMatcher.key(alias)
        var destination =
            entries.first { DictionaryEntry.folded($0.term) == DictionaryEntry.folded(suggestion.term) }
            ?? suggestion
        if !destination.aliases.contains(where: { claims($0, key: key) }) {
            destination.aliases.append(alias)
        }
        var updates = Updates(saves: [destination], removals: [])
        guard conflict(for: suggestion, in: entries) != nil else { return updates }
        for entry in entries where entry.id != destination.id {
            var updated = entry
            updated.aliases.removeAll { claims($0, key: key) }
            if claims(entry.term, key: key) {
                if updated.aliases.isEmpty {
                    updates.removals.append(entry.id)
                    continue
                }
                guard
                    let keptTerm = updated.aliases.first(where: { alias in
                        let folded = DictionaryEntry.folded(alias)
                        return owner(of: VocabularyMatcher.key(alias), in: entries)?.id == entry.id
                            && !(entries + updates.saves).contains { DictionaryEntry.folded($0.term) == folded }
                    })
                else { return nil }
                updated.term = keptTerm
                updated.replacement = entry.written
            }
            if updated != entry { updates.saves.append(updated) }
        }
        let changed = Set(updates.saves.map(\.id) + updates.removals)
        let revised = (entries.filter { !changed.contains($0.id) } + updates.saves).sorted(
            by: DictionaryEntry.listOrder)
        let before = VocabularyMatcher(entries: entries, lexicon: nil)
        let after = VocabularyMatcher(entries: revised, lexicon: nil)
        let otherAliases = entries.filter { changed.contains($0.id) }.flatMap(\.aliases)
        guard
            otherAliases.filter({ !claims($0, key: key) }).allSatisfy({
                before.apply(to: $0).text == after.apply(to: $0).text
            })
        else { return nil }
        return updates
    }

    private static func owner(of key: String, in entries: [DictionaryEntry]) -> DictionaryEntry? {
        entries.first { claims($0.term, key: key) }
            ?? entries.first { $0.aliases.contains { claims($0, key: key) } }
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

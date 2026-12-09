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

    /// An existing nonpossessive rule that a new possessive destination term would shadow.
    public static func destinationConflict(
        for suggestion: DictionaryEntry, in entries: [DictionaryEntry]
    ) -> (spelling: String, written: String)? {
        guard hasPossessiveSuffix(suggestion.term),
            !entries.contains(where: { DictionaryEntry.folded($0.term) == DictionaryEntry.folded(suggestion.term) }),
            let existing = claim(of: VocabularyMatcher.key(suggestion.term), in: entries),
            !hasPossessiveSuffix(existing.word)
        else { return nil }
        return (existing.word, existing.entry.written)
    }

    /// The dictionary edits needed to apply one explicitly confirmed correction.
    public struct Updates {
        public var saves: [DictionaryEntry]
        public var removals: [DictionaryEntry.ID]
    }

    /// Plans an explicit replacement without redirecting any other aliases.
    public static func updates(for suggestion: DictionaryEntry, in entries: [DictionaryEntry]) -> Updates? {
        guard destinationConflict(for: suggestion, in: entries) == nil else { return nil }
        guard let alias = suggestion.aliases.first else { return Updates(saves: [suggestion], removals: []) }
        let key = VocabularyMatcher.key(alias)
        var destination =
            entries.first { DictionaryEntry.folded($0.term) == DictionaryEntry.folded(suggestion.term) }
            ?? suggestion
        if !destination.aliases.contains(where: {
            claims($0, key: key) && hasPossessiveSuffix($0) == hasPossessiveSuffix(alias)
        }) {
            let index = destination.aliases.firstIndex(where: { claims($0, key: key) }) ?? destination.aliases.endIndex
            destination.aliases.insert(alias, at: index)
        }
        var updates = Updates(saves: [destination], removals: [])
        guard conflict(for: suggestion, in: entries) != nil else { return updates }
        for entry in entries where entry.id != destination.id {
            var updated = entry
            if hasPossessiveSuffix(alias),
                ([entry.term] + entry.aliases).contains(where: { claims($0, key: key) && !hasPossessiveSuffix($0) })
            {
                return nil
            }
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
        claim(of: key, in: entries)?.entry
    }

    private static func claim(of key: String, in entries: [DictionaryEntry]) -> (entry: DictionaryEntry, word: String)?
    {
        if let entry = entries.first(where: { claims($0.term, key: key) }) { return (entry, entry.term) }
        for entry in entries {
            if let alias = entry.aliases.first(where: { claims($0, key: key) }) { return (entry, alias) }
        }
        return nil
    }

    private static func claims(_ spelling: String, key: String) -> Bool {
        VocabularyMatcher.isMatchable(spelling) && VocabularyMatcher.key(spelling) == key
    }

    /// Suggests one similar-sounding spelling change, not additions, deletions, or rewrites.
    public static func entry(
        original: String, corrected: String, lexicon: any WordLexicon = EnglishLexicon()
    ) -> DictionaryEntry? {
        proposal(original: original, corrected: corrected, lexicon: lexicon)?.entry
    }

    /// Reviews the exact possessive spelling when a more specific rule already matches it.
    public static func entry(
        original: String, corrected: String, in entries: [DictionaryEntry]
    ) -> DictionaryEntry? {
        guard let proposal = proposal(original: original, corrected: corrected, lexicon: EnglishLexicon()) else {
            return nil
        }
        guard let suffix = proposal.suffix, let alias = proposal.entry.aliases.first else { return proposal.entry }
        let possessive = alias + suffix
        guard let existing = claim(of: VocabularyMatcher.key(possessive), in: entries),
            hasPossessiveSuffix(existing.word)
        else { return proposal.entry }
        return DictionaryEntry(term: proposal.entry.term + suffix, aliases: [possessive])
    }

    private static func hasPossessiveSuffix(_ word: String) -> Bool {
        ["'s", "’s"].contains(word.suffix(2).lowercased())
    }

    private static func proposal(
        original: String, corrected: String, lexicon: any WordLexicon
    ) -> (entry: DictionaryEntry, suffix: String?)? {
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
        let sharedPossessive = hasPossessiveSuffix(old) && new.hasSuffix(suffix)
        if sharedPossessive {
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
        return (DictionaryEntry(term: new, aliases: [old]), sharedPossessive ? String(suffix) : nil)
    }

    private static func isLatinLetter(_ byte: UInt8) -> Bool { (97...122).contains(byte) }
}

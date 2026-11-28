// FormatterLanguage.swift
// What the rule formatter knows per language: which standalone words are
// fillers, and which languages have number rules. A word that is a filler in
// one language is a real word in another ("um" means "a" in Portuguese), so
// nothing here applies unless the language of the transcript is given.

/// Language-dependent tables for `RuleFormatter`.
public enum FormatterLanguage {
    /// Fillers by primary language subtag. A language without an entry has no filler removal.
    static let fillers: [String: Set<String>] = [
        "en": ["um", "uh", "uhm", "umm", "uhh", "erm", "hmm"],
        "de": ["äh", "ähm", "öhm", "hm", "hmm"],
        "fr": ["euh", "heu", "hum"],
    ]

    /// The primary subtag of a language identifier, lower-cased: `en` for `en-GB` and `EN_us`.
    public static func primarySubtag(of language: String?) -> String? {
        guard let language, let first = language.split(whereSeparator: { $0 == "-" || $0 == "_" }).first else {
            return nil
        }
        return first.lowercased()
    }

    /// Standalone words removed from a transcript in `language`; empty when the language is unknown.
    public static func fillers(for language: String?) -> Set<String> {
        primarySubtag(of: language).flatMap { fillers[$0] } ?? []
    }

    /// Whether spoken numbers are rewritten for `language`. Only English has rules so far.
    public static func hasNumberRules(for language: String?) -> Bool {
        primarySubtag(of: language) == "en"
    }

    /// Languages with at least one language-specific rule, for a language picker.
    public static var languagesWithRules: [String] { fillers.keys.sorted() }
}

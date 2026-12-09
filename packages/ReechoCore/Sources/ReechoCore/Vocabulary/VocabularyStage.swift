// VocabularyStage.swift
// The pipeline stage that applies the personal dictionary. It runs last, after
// the rule formatter, so the dictionary has the final say on how a term is
// written. The stage is optional in the graph: if the dictionary cannot be
// read, the transcript passes through and the run reports the fallback.

/// Pipeline stage that writes dictionary terms the user's way.
public struct VocabularyStage: Stage {
    public static let stageID = "vocabulary"
    public let id = VocabularyStage.stageID
    private let store: any DictionaryStore
    private let lexicons: [String: any WordLexicon]
    private let options: VocabularyMatcherOptions

    /// - Parameters:
    ///   - store: The dictionary, read for every recording so an edit applies to the next dictation.
    ///   - lexicons: The ordinary words of each dictation language (by primary language subtag) that
    ///     are never replaced by a similar-sounding term. A language without a list gets exact
    ///     matches only: without a list every word of that language would look invented.
    public init(
        store: any DictionaryStore, lexicons: [String: any WordLexicon] = ["en": EnglishLexicon()],
        options: VocabularyMatcherOptions = VocabularyMatcherOptions()
    ) {
        self.store = store
        self.lexicons = lexicons
        self.options = options
    }

    public func process(_ payload: PipelinePayload) async throws -> PipelinePayload {
        var payload = payload
        guard !payload.hasVerbatimText, !payload.text.isEmpty else { return payload }
        // No language means the default, English, as in the rule formatter.
        let lexicon = lexicons[FormatterLanguage.primarySubtag(of: payload.language) ?? "en"]
        let matcher = VocabularyMatcher(entries: try store.allEntries(), lexicon: lexicon, options: options)
        let result = matcher.apply(to: payload.text)
        payload.text = result.text
        payload.vocabularyReplacements = result.replacements
        return payload
    }
}

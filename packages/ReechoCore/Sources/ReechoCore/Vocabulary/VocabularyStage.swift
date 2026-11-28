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
    private let lexicon: any WordLexicon
    private let options: VocabularyMatcherOptions

    /// - Parameters:
    ///   - store: The dictionary, read for every recording so an edit applies to the next dictation.
    ///   - lexicon: The ordinary words that are never replaced by a similar-sounding term.
    public init(
        store: any DictionaryStore, lexicon: any WordLexicon = EnglishLexicon(),
        options: VocabularyMatcherOptions = VocabularyMatcherOptions()
    ) {
        self.store = store
        self.lexicon = lexicon
        self.options = options
    }

    public func process(_ payload: PipelinePayload) async throws -> PipelinePayload {
        var payload = payload
        guard !payload.text.isEmpty else { return payload }
        let matcher = VocabularyMatcher(entries: try store.allEntries(), lexicon: lexicon, options: options)
        let result = matcher.apply(to: payload.text)
        payload.text = result.text
        payload.vocabularyReplacements = result.replacements
        return payload
    }
}

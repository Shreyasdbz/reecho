// Covers positive spelling suggestions and the guard against learning rewrites.

import Testing

@testable import ReechoCore

@Suite struct CorrectionSuggestionTests {
    @Test func aChangedSpellingCanBecomeAnExplicitDictionaryEntry() async throws {
        let original = "We’re moving the site to Versal tomorrow."
        let corrected = "We’re moving the site to Vercel tomorrow."
        let suggestion = try #require(CorrectionSuggestion.entry(original: original, corrected: corrected))
        #expect(suggestion.term == "Vercel")
        #expect(suggestion.aliases == ["Versal"])
        let dictionary = InMemoryDictionaryStore()
        let stage = VocabularyStage(store: dictionary)
        #expect(try await stage.process(PipelinePayload(text: original)).text == original)
        try dictionary.save(suggestion)
        #expect(try await stage.process(PipelinePayload(text: original)).text == corrected)
    }

    @Test(arguments: [
        ("Share this with Sara.", "Share this with Sarah."),
        ("She rides a horse.", "She rides a house."),
        ("Visit https://versal.test.", "Visit https://vercel.test."),
        ("We use Versal.", "We use Vercel?"),
        ("We use Versal.", "We use verSAL."),
        ("We use Versal.", "We use Versal."),
        ("We use Versal.", "We use a Versal."),
        ("Get Versal and Jon.", "Get Vercel and John."),
        ("Get Versal", "Get Zeppelin"),
        ("Buenos días", "Buenos dias"),
    ]) func ordinaryWordsRewritesAndNonSpellingChangesDoNotProposeAnEntry(original: String, corrected: String) {
        #expect(CorrectionSuggestion.entry(original: original, corrected: corrected) == nil)
    }
}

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

    @Test(arguments: [true, false]) func replacingAClaimChangesTheEffectiveRule(isTerm: Bool) throws {
        let owner =
            isTerm
            ? DictionaryEntry(term: "Versal", replacement: "Verscel")
            : DictionaryEntry(term: "Verscel", aliases: ["versal", "Versell"])
        let dictionary = InMemoryDictionaryStore()
        try dictionary.save(owner)
        let entries = try dictionary.allEntries()
        let suggestion = try #require(CorrectionSuggestion.entry(original: "Versal", corrected: "Vercel"))
        #expect(CorrectionSuggestion.conflict(for: suggestion, in: entries)?.id == owner.id)
        #expect(VocabularyMatcher(entries: entries).apply(to: "Versal").text == "Verscel")
        for update in CorrectionSuggestion.updates(for: suggestion, in: entries) { try dictionary.save(update) }
        let updated = try dictionary.allEntries()
        let matcher = VocabularyMatcher(entries: updated)
        #expect(matcher.apply(to: "Versal").text == "Vercel")
        #expect(updated.contains { $0.id == owner.id })
        if !isTerm { #expect(matcher.apply(to: "Versell").text == "Verscel") }
    }

    @Test func correctionAddsAnAliasToTheExistingTerm() throws {
        let dictionary = InMemoryDictionaryStore()
        let existing = DictionaryEntry(term: "Vercel", aliases: ["Vercell"])
        try dictionary.save(existing)
        let entries = try dictionary.allEntries()
        let suggestion = try #require(CorrectionSuggestion.entry(original: "Versal", corrected: "vercel"))
        #expect(CorrectionSuggestion.conflict(for: suggestion, in: entries) == nil)
        let updates = CorrectionSuggestion.updates(for: suggestion, in: entries)
        for update in updates { try dictionary.save(update) }
        let saved = try #require(try dictionary.allEntries().first)
        #expect(try dictionary.allEntries().count == 1)
        #expect(saved.id == existing.id)
        #expect(saved.term == existing.term)
        #expect(saved.aliases == ["Vercell", "Versal"])
        #expect(VocabularyMatcher(entries: [saved]).apply(to: "Versal").text == "Vercel")
    }

    @Test(arguments: ["'s", "’s"]) func correctionKeepsASharedPossessive(suffix: String) throws {
        let original = "Check Versal\(suffix), please."
        let corrected = "Check Vercel\(suffix), please."
        let suggestion = try #require(CorrectionSuggestion.entry(original: original, corrected: corrected))
        #expect(suggestion.term == "Vercel")
        #expect(suggestion.aliases == ["Versal"])
        #expect(VocabularyMatcher(entries: [suggestion]).apply(to: original).text == corrected)
    }

    @Test(arguments: [
        ("Share this with Sara.", "Share this with Sarah."),
        ("She rides a horse.", "She rides a house."),
        ("Visit https://versal.test.", "Visit https://vercel.test."),
        ("We use Versal.", "We use Vercel?"),
        ("Check Versal's.", "Check Vercel."),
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

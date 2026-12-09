// Covers positive spelling suggestions and the guard against learning rewrites.

import Testing

@testable import ReechoCore

@Suite struct CorrectionSuggestionTests {
    @Test func reviewDistinguishesMissingTextUnchangedTextAndUnsupportedEdits() {
        let original = "We use Versal."
        #expect(CorrectionSuggestion.reviewState(original: original, corrected: " \n") == .awaitingText)
        #expect(CorrectionSuggestion.reviewState(original: original, corrected: "We\nuse  Versal.") == .unchanged)
        #expect(CorrectionSuggestion.reviewState(original: original, corrected: "We used it.") == .unsupported)
        guard
            case .suggestion(let entry) = CorrectionSuggestion.reviewState(
                original: original, corrected: "We use Vercel.")
        else {
            Issue.record("Expected a spelling suggestion")
            return
        }
        #expect(entry.aliases == ["Versal"])
        #expect(entry.term == "Vercel")
    }

    @Test func replacementPlanReportsTheExistingDestinationsWrittenText() throws {
        let owner = DictionaryEntry(term: "Versal", replacement: "Verscel")
        let destination = DictionaryEntry(term: "Vercel", replacement: "Vercel Inc.")
        let suggestion = try #require(CorrectionSuggestion.entry(original: "Versal", corrected: "Vercel"))
        let entries = [owner, destination]
        #expect(CorrectionSuggestion.conflict(for: suggestion, in: entries)?.term == "Versal")
        let updates = try #require(CorrectionSuggestion.updates(for: suggestion, in: entries))
        #expect(updates.saves.first?.written == "Vercel Inc.")
    }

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
            ? DictionaryEntry(term: "Versal", aliases: ["Versell", "Versall"], replacement: "Verscel")
            : DictionaryEntry(term: "Verscel", aliases: ["versal", "Versell", "Versall"])
        let dictionary = InMemoryDictionaryStore()
        try dictionary.save(owner)
        let entries = try dictionary.allEntries()
        let suggestion = try #require(CorrectionSuggestion.entry(original: "Versal", corrected: "Vercel"))
        #expect(CorrectionSuggestion.conflict(for: suggestion, in: entries)?.id == owner.id)
        #expect(VocabularyMatcher(entries: entries).apply(to: "Versal").text == "Verscel")
        let updates = try #require(CorrectionSuggestion.updates(for: suggestion, in: entries))
        for update in updates.saves { try dictionary.save(update) }
        for id in updates.removals { try dictionary.delete(id) }
        let updated = try dictionary.allEntries()
        let matcher = VocabularyMatcher(entries: updated)
        #expect(matcher.apply(to: "Versal").text == "Vercel")
        #expect(updated.contains { $0.id == owner.id })
        #expect(matcher.apply(to: "Versell").text == "Verscel")
        #expect(matcher.apply(to: "Versall").text == "Verscel")
        #expect(updated.first { $0.term == "Vercel" }?.aliases == ["Versal"])
    }

    @Test func correctionAddsAnAliasToTheExistingTerm() throws {
        let dictionary = InMemoryDictionaryStore()
        let existing = DictionaryEntry(term: "Vercel", aliases: ["Vercell"])
        try dictionary.save(existing)
        let entries = try dictionary.allEntries()
        let suggestion = try #require(CorrectionSuggestion.entry(original: "Versal", corrected: "vercel"))
        #expect(CorrectionSuggestion.conflict(for: suggestion, in: entries) == nil)
        let updates = try #require(CorrectionSuggestion.updates(for: suggestion, in: entries))
        for update in updates.saves { try dictionary.save(update) }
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

    @Test(arguments: [true, false]) func correctionReplacesThePossessiveOverride(isTerm: Bool) throws {
        let owner =
            isTerm
            ? DictionaryEntry(term: "Versal’s", replacement: "Verscel’s")
            : DictionaryEntry(term: "Verscel’s", aliases: ["Versal’s"])
        let base = DictionaryEntry(term: "Versal", replacement: "Versell")
        let dictionary = InMemoryDictionaryStore([owner, base])
        let entries = try dictionary.allEntries()
        let suggestion = try #require(
            CorrectionSuggestion.entry(original: "Versal's guide", corrected: "Vercel's guide", in: entries))
        #expect(suggestion.aliases == ["Versal's"])
        #expect(CorrectionSuggestion.conflict(for: suggestion, in: entries)?.id == owner.id)
        #expect(VocabularyMatcher(entries: entries).apply(to: "Versal's").text == "Verscel’s")
        let updates = try #require(CorrectionSuggestion.updates(for: suggestion, in: entries))
        for update in updates.saves { try dictionary.save(update) }
        for id in updates.removals { try dictionary.delete(id) }
        let matcher = VocabularyMatcher(entries: try dictionary.allEntries())
        #expect(matcher.apply(to: "Versal's guide").text == "Vercel's guide")
        #expect(matcher.apply(to: "Versal").text == "Versell")
    }

    @Test func existingDestinationKeepsBothItsPluralAliasAndTheReviewedPossessive() throws {
        let destination = DictionaryEntry(term: "Vercel’s", aliases: ["Versals"])
        let owner = DictionaryEntry(term: "Versal’s", replacement: "Verscel’s")
        let dictionary = InMemoryDictionaryStore([destination, owner])
        let entries = try dictionary.allEntries()
        let suggestion = try #require(
            CorrectionSuggestion.entry(original: "Versal’s guide", corrected: "Vercel’s guide", in: entries))
        let updates = try #require(CorrectionSuggestion.updates(for: suggestion, in: entries))
        for update in updates.saves { try dictionary.save(update) }
        for id in updates.removals { try dictionary.delete(id) }
        let saved = try dictionary.allEntries()
        #expect(saved.first { $0.id == destination.id }?.aliases == ["Versals", "Versal’s"])
        let matcher = VocabularyMatcher(entries: saved)
        #expect(matcher.apply(to: "Versal’s guide").text == "Vercel’s guide")
        #expect(matcher.apply(to: "Versals").text == "Vercel’s")
    }

    @Test func aNewPossessiveDestinationCannotShadowAnUnrelatedPluralAlias() throws {
        let plural = DictionaryEntry(term: "Vercel accounts", aliases: ["Vercels"])
        let owner = DictionaryEntry(term: "Versal’s", replacement: "Verscel’s")
        let dictionary = InMemoryDictionaryStore([plural, owner])
        let entries = try dictionary.allEntries()
        let suggestion = try #require(
            CorrectionSuggestion.entry(original: "Versal’s guide", corrected: "Vercel’s guide", in: entries))
        #expect(CorrectionSuggestion.conflict(for: suggestion, in: entries)?.id == owner.id)
        let updates = try #require(CorrectionSuggestion.updates(for: suggestion, in: entries))
        for update in updates.saves { try dictionary.save(update) }
        for id in updates.removals { try dictionary.delete(id) }
        let matcher = VocabularyMatcher(entries: try dictionary.allEntries())
        #expect(matcher.apply(to: "Vercels").text == "Vercel accounts")
        #expect(matcher.apply(to: "Versal’s guide").text == "Vercel’s guide")
    }

    @Test func addingAPluralAliasDoesNotBreakTheExistingPossessiveAlias() throws {
        let destination = DictionaryEntry(term: "Vercels", aliases: ["Versal’s"])
        let entries = [destination]
        let suggestion = try #require(CorrectionSuggestion.entry(original: "Versals", corrected: "Vercels"))
        let updates = try #require(CorrectionSuggestion.updates(for: suggestion, in: entries))
        let saved = try #require(updates.saves.first)
        #expect(saved.id == destination.id)
        #expect(saved.aliases == ["Versal’s", "Versals"])
        let matcher = VocabularyMatcher(entries: [saved], lexicon: nil)
        #expect(matcher.apply(to: "Versals").text == "Vercels")
        #expect(matcher.apply(to: "Versal’s guide").text == "Vercels guide")
    }

    @Test(arguments: ["", "s", "'s"]) func correctedSpellingCannotClaimAnExistingAlias(suffix: String) throws {
        let owner = DictionaryEntry(term: "Existing text", aliases: ["Vercel\(suffix)"])
        let entries = [owner]
        let suggestion = try #require(
            CorrectionSuggestion.entry(original: "Versal\(suffix)", corrected: "Vercel\(suffix)", in: entries))
        #expect(CorrectionSuggestion.conflict(for: suggestion, in: entries) == nil)
        #expect(CorrectionSuggestion.destinationConflict(for: suggestion, in: entries)?.id == owner.id)
        #expect(CorrectionSuggestion.updates(for: suggestion, in: entries) == nil)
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

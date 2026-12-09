// VocabularyMatcherTests.swift
// The dictionary applied to transcripts: what the exact pass and the similar
// pass replace, and what the guards leave alone. The transcripts are spellings
// the real engine produced for the vocabulary eval corpus.

import Foundation
import Testing

@testable import ReechoCore

private let ordinary = SetLexicon([
    "whisper", "shares", "transform", "oath", "vector", "super", "base", "fluid", "audio", "tail", "scale", "light",
    "echo", "cube", "control", "the", "he", "notes", "a", "we", "in", "to", "is", "on", "don't", "don", "maria",
    "store", "history", "search", "graph",
])

private func matcher(_ entries: [DictionaryEntry]) -> VocabularyMatcher {
    VocabularyMatcher(entries: entries, lexicon: ordinary)
}

private let dictionary = [
    DictionaryEntry(term: "Supabase"), DictionaryEntry(term: "Vercel"), DictionaryEntry(term: "Grafana"),
    DictionaryEntry(term: "SQLite"), DictionaryEntry(term: "Reecho"), DictionaryEntry(term: "FluidAudio"),
    DictionaryEntry(term: "ADR"), DictionaryEntry(term: "gRPC"), DictionaryEntry(term: "PostgreSQL"),
    DictionaryEntry(term: "Tailscale"), DictionaryEntry(term: "Wispr"), DictionaryEntry(term: "Shreyas"),
    DictionaryEntry(term: "Terraform"), DictionaryEntry(term: "OAuth"), DictionaryEntry(term: "pgvector"),
    DictionaryEntry(term: "Saoirse", aliases: ["seersha", "sir sha"]),
    DictionaryEntry(term: "kubectl", aliases: ["cube control"]),
]

@Suite struct VocabularyMatcherTests {
    @Test(arguments: [
        ("The engine is loaded through fluid audio.", "The engine is loaded through FluidAudio."),
        ("Write an A D R first.", "Write an ADR first."),
        ("They talk over GRPC.", "They talk over gRPC."),
        ("I dictated this with re-echo.", "I dictated this with Reecho."),
        ("It is in PostgresQL.", "It is in PostgreSQL."),
        ("Connect over tailscale first.", "Connect over Tailscale first."),
        ("Run cube control get pods.", "Run kubectl get pods."),
        ("I asked Sir Sha to look.", "I asked Saoirse to look."),
    ])
    func exactPassWritesTheTermWhateverTheSpacingAndCase(input: String, expected: String) {
        let result = matcher(dictionary).apply(to: input)
        #expect(result.text == expected)
        #expect(result.replacements.map(\.kind) == [.exact])
    }

    @Test(arguments: [
        ("The login is handled by Superbase.", "The login is handled by Supabase."),
        ("Deploy the preview to Versal.", "Deploy the preview to Vercel."),
        ("Check the graph in Grafina.", "Check the graph in Grafana."),
        ("Check the graph in graphina.", "Check the graph in Grafana."),
        ("It is kept in SQ Light.", "It is kept in SQLite."),
        ("Rie Echo keeps its history.", "Reecho keeps its history."),
        ("Shreas moved the site.", "Shreyas moved the site."),
        ("I asked Searsha to look.", "I asked Saoirse to look."),
    ])
    func similarPassReplacesWhatIsNotAnOrdinaryWord(input: String, expected: String) {
        let result = matcher(dictionary).apply(to: input)
        #expect(result.text == expected)
        #expect(result.replacements.map(\.kind) == [.similar])
    }

    @Test(arguments: [
        "She spoke in a whisper.", "He shares the notes.", "We want to transform the platform.",
        "He took an oath.", "Draw a vector.", "The database is on a super base.",
        "The fluid moved through the audio cable.", "A tail and each scale.", "We store the history in a search.",
    ])
    func ordinaryWordsAreLeftAlone(input: String) {
        let result = matcher(dictionary).apply(to: input)
        #expect(result.text == input)
        #expect(result.replacements.isEmpty)
    }

    @Test func aTermThatStartsOrEndsWithASymbolIsMatchedOnlyByItsSoundsLike() {
        let matcher = matcher([
            DictionaryEntry(term: "C++", aliases: ["c plus plus"]), DictionaryEntry(term: ".NET"),
        ])
        #expect(matcher.apply(to: "Plan C is in C++ on the net.").text == "Plan C is in C++ on the net.")
        #expect(matcher.apply(to: "Written in C plus plus.").text == "Written in C++.")
    }

    @Test func aTermWrittenWithAPossessiveTakesTheTranscriptsPossessive() {
        let matcher = matcher([DictionaryEntry(term: "Trader Joe\u{2019}s"), DictionaryEntry(term: "Saoirse")])
        #expect(matcher.apply(to: "We went to trader joe's today.").text == "We went to Trader Joe\u{2019}s today.")
        #expect(matcher.apply(to: "It is saoirse's turn.").text == "It is Saoirse's turn.")
        let plural = VocabularyMatcher(
            entries: [DictionaryEntry(term: "Teams", replacement: "Microsoft Teams")], lexicon: SetLexicon(["team"]))
        #expect(plural.apply(to: "The team's ready.").text == "The team's ready.")
    }

    @Test(arguments: [true, false]) func pluralAndPossessiveAliasesCanShareAKey(pluralFirst: Bool) async throws {
        let plural = DictionaryEntry(term: "Vercel accounts", aliases: ["Versals"])
        let possessive = DictionaryEntry(term: "Vercel’s", aliases: ["Versal’s"])
        let entries = pluralFirst ? [plural, possessive] : [possessive, plural]
        let matcher = VocabularyMatcher(entries: entries, lexicon: nil)
        #expect(matcher.apply(to: "Versals").text == "Vercel accounts")
        #expect(matcher.apply(to: "Versal's guide").text == "Vercel’s guide")
        let stage = VocabularyStage(store: InMemoryDictionaryStore(entries))
        let payload = PipelinePayload(text: "Versals and Versal's guide")
        #expect(try await stage.process(payload).text == "Vercel accounts and Vercel’s guide")
    }

    @Test func aSpellingLongerThanTheUsualSpanStillMatches() {
        let matcher = matcher([DictionaryEntry(term: "my work email address please", replacement: "a@b.example")])
        #expect(matcher.apply(to: "Send it to my work email address please.").text == "Send it to a@b.example.")
    }

    @Test(arguments: [true, false]) func fuzzyPluralUsesThePluralAliasInEitherOrder(pluralFirst: Bool) throws {
        let plural = DictionaryEntry(term: "Billing accounts", aliases: ["Versals"])
        let possessive = DictionaryEntry(term: "Customer’s", aliases: ["Versal’s"])
        let entries = pluralFirst ? [plural, possessive] : [possessive, plural]
        let matcher = VocabularyMatcher(entries: entries, lexicon: SetLexicon([]))
        let replacement = try #require(matcher.apply(to: "Versells").replacements.first)
        #expect(replacement.entryID == plural.id)
        #expect(replacement.kind == .similar)
        #expect(matcher.apply(to: "Versal’s").text == "Customer’s")
    }

    @Test func anAccentedOrdinaryWordIsStillOrdinary() {
        let matcher = VocabularyMatcher(entries: [DictionaryEntry(term: "Native")], lexicon: SetLexicon(["naive"]))
        #expect(matcher.apply(to: "That is na\u{00EF}ve.").text == "That is na\u{00EF}ve.")
    }

    @Test func wordsSeparatedByPunctuationAreNotOneTerm() {
        #expect(
            matcher(dictionary).apply(to: "Pour the fluid. Audio is next.").text == "Pour the fluid. Audio is next.")
        #expect(matcher(dictionary).apply(to: "A cube, control it.").text == "A cube, control it.")
    }

    @Test func aWordWithAnApostropheIsOneWordAndAPossessiveSurvives() {
        let entries = [DictionaryEntry(term: "Don"), DictionaryEntry(term: "Saoirse", aliases: ["seersha"])]
        #expect(matcher(entries).apply(to: "I don't know, don.").text == "I don't know, Don.")
        #expect(matcher(entries).apply(to: "It is Seersha's laptop.").text == "It is Saoirse's laptop.")
        #expect(matcher(entries).apply(to: "It is Seersha\u{2019}s laptop.").text == "It is Saoirse\u{2019}s laptop.")
    }

    @Test func replacementTextIsWrittenInsteadOfTheTerm() {
        let entry = DictionaryEntry(term: "my work email", replacement: "saoirse@example.com")
        let result = matcher([entry]).apply(to: "Send it to my work email today.")
        #expect(result.text == "Send it to saoirse@example.com today.")
        #expect(
            result.replacements == [
                VocabularyReplacement(
                    entryID: entry.id, original: "my work email", written: "saoirse@example.com", kind: .exact)
            ])
    }

    @Test func textAlreadyWrittenTheDictionaryWayIsNotReported() {
        let result = matcher(dictionary).apply(to: "Supabase and Vercel.")
        #expect(result.text == "Supabase and Vercel.")
        #expect(result.replacements.isEmpty)
    }

    @Test func aTermWinsOverAnotherEntrysAliasAndTheLongestRunWins() {
        let entries = [
            DictionaryEntry(term: "Kube", aliases: ["cube control"]), DictionaryEntry(term: "Cube Control"),
            DictionaryEntry(term: "cube"),
        ]
        #expect(matcher(entries).apply(to: "open cube control now").text == "open Cube Control now")
    }

    @Test func shortWordsNeedAnExactMatchAndAShortNearMissIsRefused() {
        let entries = [DictionaryEntry(term: "WER"), DictionaryEntry(term: "Mario"), DictionaryEntry(term: "Kira")]
        // "Maria" is one letter from "Mario" but is a name in the lexicon; "Kiro" is one letter in four
        // from "Kira", too much for a short word; "Wir" is shorter than the similar pass looks at.
        #expect(matcher(entries).apply(to: "Maria and Kiro saw Wir.").text == "Maria and Kiro saw Wir.")
        #expect(matcher(entries).apply(to: "Ask Marioo.").text == "Ask Mario.")
        #expect(matcher([DictionaryEntry(term: "Karim")]).apply(to: "Ask Torim.").text == "Ask Torim.")
        #expect(matcher([DictionaryEntry(term: "Kamal")]).apply(to: "Ask Kobul.").text == "Ask Kobul.")
    }

    @Test func numbersAreOrdinaryAndAnEmptyDictionaryChangesNothing() {
        #expect(matcher([DictionaryEntry(term: "2024a")]).apply(to: "In 2024 we").text == "In 2024 we")
        let empty = matcher([])
        #expect(empty.isEmpty)
        #expect(empty.apply(to: "Superbase").text == "Superbase")
        #expect(matcher([DictionaryEntry(term: "Supabase")]).apply(to: "").text == "")
    }

    @Test func accentsAndCaseDoNotMatter() {
        #expect(matcher([DictionaryEntry(term: "Zoë")]).apply(to: "ask zoe now").text == "ask Zoë now")
        #expect(VocabularyMatcher.key("Re-Écho 2") == "reecho2")
    }

    @Test func severalTermsInOneTranscript() {
        let result = matcher(dictionary).apply(to: "Superbase is on PostgresQL, not SQ Light.")
        #expect(result.text == "Supabase is on PostgreSQL, not SQLite.")
        #expect(result.replacements.map(\.original) == ["Superbase", "PostgresQL", "SQ Light"])
    }
}

@Suite struct PhoneticKeyTests {
    @Test(arguments: [
        ("superbase", "supabase"), ("versal", "vercel"), ("graphina", "grafana"), ("sqlight", "sqlite"),
        ("rieecho", "reecho"), ("phase", "faze"), ("which", "wich"), ("xero", "ksero"),
    ])
    func spellingsThatSoundAlikeShareAKey(first: String, second: String) {
        #expect(PhoneticKey.key(first) == PhoneticKey.key(second))
    }

    @Test func keysKeepWhatTellsWordsApart() {
        #expect(PhoneticKey.key("whisper") == "wsp")
        #expect(PhoneticKey.key("echo") == "ax")
        #expect(PhoneticKey.key("hello") == "hl")
        #expect(PhoneticKey.key("") == "")
        #expect(PhoneticKey.key("oath") != PhoneticKey.key("vector"))
    }

    @Test func editDistance() {
        #expect(EditDistance.levenshtein("kitten", "sitting") == 3)
        #expect(EditDistance.levenshtein("", "abc") == 3)
        #expect(EditDistance.levenshtein("abc", "") == 3)
        #expect(EditDistance.similarity("", "") == 1)
        #expect(EditDistance.similarity("abcd", "abcf") == 0.75)
    }
}

@Suite struct EnglishLexiconTests {
    @Test func theBundledListKnowsOrdinaryWordsAndNamesButNotInventedOnes() {
        let lexicon = EnglishLexicon()
        #expect(EnglishLexicon.count > 70_000)
        for word in ["whisper", "shares", "transform", "oath", "don't", "maria", "colour", "color"] {
            #expect(lexicon.contains(word), "\(word)")
        }
        for word in ["superbase", "versal", "grafina", "kubernetes", "shreas"] {
            #expect(!lexicon.contains(word), "\(word)")
        }
    }

    @Test func theDefaultMatcherUsesTheBundledList() {
        let matcher = VocabularyMatcher(entries: [DictionaryEntry(term: "Wispr"), DictionaryEntry(term: "Supabase")])
        #expect(matcher.apply(to: "A whisper about Superbase.").text == "A whisper about Supabase.")
    }
}

// DictionaryStoreTests.swift
// The dictionary store protocol checked against both engines, the rules an
// entry has to meet, and import and export.

import Foundation
import Testing

@testable import ReechoCore

private func date(_ seconds: Double) -> Date { Date(timeIntervalSince1970: 1_700_000_000 + seconds) }

@Suite struct DictionaryStoreTests {
    enum Engine: CaseIterable {
        case memory
        case sqlite
    }

    private let database = TemporaryDatabase()
    private var url: URL { database.directory.appendingPathComponent("Dictionary/dictionary.sqlite") }

    private func store(_ engine: Engine) throws -> any DictionaryStore {
        switch engine {
        case .memory:
            return InMemoryDictionaryStore()
        case .sqlite:
            #if canImport(SQLite3)
                return try SQLiteDictionaryStore(url: url)
            #else
                return InMemoryDictionaryStore()
            #endif
        }
    }

    @Test(arguments: Engine.allCases)
    func savedEntriesComeBackSortedByTerm(engine: Engine) throws {
        let store = try store(engine)
        let saoirse = DictionaryEntry(
            term: "Saoirse", aliases: ["seersha", "sir sha"], createdAt: date(0), modifiedAt: date(5))
        let email = DictionaryEntry(term: "my email", replacement: "me@example.com", createdAt: date(1))
        try store.save(DictionaryEntry(term: "kubectl", createdAt: date(2)))
        try store.save(saoirse)
        try store.save(email)
        let entries = try store.allEntries()
        #expect(entries.map(\.term) == ["kubectl", "my email", "Saoirse"])
        #expect(entries[2] == saoirse)
        #expect(entries[1] == email)
    }

    @Test func suggestsDistinctWordsFromHistoryInReadingOrder() {
        let transcript = "Café, CAFE! 📝 123. Atelier and Saoirse."
        #expect(DictionaryEntry.suggestedTerms(in: transcript) == ["Café", "Atelier", "and", "Saoirse"])
        #expect(DictionaryEntry.suggestedTerms(in: transcript, limit: 2) == ["Café", "Atelier"])
        #expect(DictionaryEntry.suggestedTerms(in: transcript, limit: 0).isEmpty)
        #expect(DictionaryEntry.suggestedTerms(in: String(repeating: "s", count: 101)).isEmpty)
    }

    @Test func suggestionsKeepTermSymbolsButNotSentencePunctuation() {
        let transcript = "“C++”, (C#), .NET, Wi-Fi, Wi‑Fi, F#-sharp, U.S., node.js. net. Done...next!"
        #expect(
            DictionaryEntry.suggestedTerms(in: transcript)
                == ["C++", "C#", ".NET", "Wi-Fi", "Wi‑Fi", "F#-sharp", "U.S.", "node.js", "net", "Done", "next"])
        #expect(DictionaryEntry.suggestedTerms(in: "C++ and c++.", limit: 1) == ["C++"])
        #expect(DictionaryEntry.suggestedTerms(in: "C++ and c++.") == ["C++", "and"])
        #expect(DictionaryEntry.suggestedTerms(in: String(repeating: "s", count: 99) + "++").isEmpty)

        let entries = DictionaryEntry.suggestedTerms(in: ".NET").map { DictionaryEntry(term: $0) }
        #expect(VocabularyMatcher(entries: entries).apply(to: "Cast a net.").text == "Cast a net.")
    }

    @Test func replacementForPunctuatedSuggestionNeedsAMatchableSoundsLike() throws {
        let term = try #require(DictionaryEntry.suggestedTerms(in: "Try .NET.").first { $0.hasPrefix(".") })
        let store = InMemoryDictionaryStore()
        var entry = try store.save(DictionaryEntry(term: term, replacement: "the runtime"))
        #expect(entry.replacementNeedsSoundsLike)
        #expect(VocabularyMatcher(entries: [entry]).apply(to: "Try dot net.").text == "Try dot net.")

        entry.aliases = [".Net", "C#"]
        #expect(entry.replacementNeedsSoundsLike)
        entry.aliases.append(" dot net ")
        #expect(!entry.replacementNeedsSoundsLike)
        let matcher = VocabularyMatcher(entries: [try store.save(entry)])
        #expect(matcher.apply(to: "Try dot net.").text == "Try the runtime.")
        #expect(matcher.apply(to: "Try a net.").text == "Try a net.")

        #expect(!DictionaryEntry(term: "Wi-Fi", replacement: "network").replacementNeedsSoundsLike)
        #expect(!DictionaryEntry(term: ".NET", replacement: " \n").replacementNeedsSoundsLike)
    }

    @Test func filtersByCustomizationWithoutMakingTypesMutuallyExclusive() {
        let term = DictionaryEntry(term: "Atelier")
        let sound = DictionaryEntry(term: "Saoirse", aliases: ["seer sha"])
        let replacement = DictionaryEntry(term: "work email", replacement: "sample@example.com")
        let both = DictionaryEntry(term: "my link", aliases: ["my ink"], replacement: "example.com")
        let entries = [term, sound, replacement, both]
        #expect(entries.filter(DictionaryFilter.all.includes) == entries)
        #expect(entries.filter(DictionaryFilter.alternateSpellings.includes) == [sound, both])
        #expect(entries.filter(DictionaryFilter.replacements.includes) == [replacement, both])
    }

    @Test(arguments: Engine.allCases)
    func savingAnExistingIdentifierReplacesTheEntry(engine: Engine) throws {
        let store = try store(engine)
        var entry = try store.save(DictionaryEntry(term: "Vercel", createdAt: date(0)))
        entry.term = "Vercel Inc"
        entry.aliases = ["versal"]
        entry.modifiedAt = date(9)
        try store.save(entry)
        #expect(try store.allEntries() == [entry])
    }

    @Test(arguments: Engine.allCases)
    func twoEntriesCannotHaveTheSameTerm(engine: Engine) throws {
        let store = try store(engine)
        try store.save(DictionaryEntry(term: "Zoë"))
        #expect(throws: DictionaryError.duplicate("ZOE")) { try store.save(DictionaryEntry(term: " ZOE ")) }
        #expect(try store.allEntries().count == 1)
    }

    @Test(arguments: Engine.allCases)
    func invalidEntriesAreRefused(engine: Engine) throws {
        let store = try store(engine)
        #expect(throws: DictionaryError.emptyTerm) { try store.save(DictionaryEntry(term: " -- ")) }
        let long = String(repeating: "a", count: DictionaryEntry.maximumLength + 1)
        #expect(throws: DictionaryError.tooLong(long)) { try store.save(DictionaryEntry(term: long)) }
        #expect(try store.allEntries().isEmpty)
    }

    @Test(arguments: Engine.allCases)
    func searchLooksAtTermsAliasesAndReplacements(engine: Engine) throws {
        let store = try store(engine)
        try store.save(DictionaryEntry(term: "Saoirse", aliases: ["seersha"]))
        try store.save(DictionaryEntry(term: "my email", replacement: "me@example.com"))
        try store.save(DictionaryEntry(term: "Café Müller"))
        #expect(try store.entries(matching: "SEER").map(\.term) == ["Saoirse"])
        #expect(try store.entries(matching: "example").map(\.term) == ["my email"])
        #expect(try store.entries(matching: "cafe muller").map(\.term) == ["Café Müller"])
        #expect(try store.entries(matching: "nothing").isEmpty)
    }

    @Test(arguments: Engine.allCases)
    func deleteRemovesOneAndDeleteAllRemovesEverything(engine: Engine) throws {
        let store = try store(engine)
        let first = try store.save(DictionaryEntry(term: "one"))
        try store.save(DictionaryEntry(term: "two"))
        try store.delete(first.id)
        #expect(try store.allEntries().map(\.term) == ["two"])
        try store.deleteAll()
        #expect(try store.allEntries().isEmpty)
    }

    #if canImport(SQLite3)
        @Test func entriesSurviveReopeningAndTheFileIsPrivate() throws {
            let entry = DictionaryEntry(
                term: "Saoirse", aliases: ["seersha"], replacement: "Saoirse R.", createdAt: date(3))
            try SQLiteDictionaryStore(url: url).save(entry)
            #expect(try SQLiteDictionaryStore(url: url).allEntries() == [entry])
            let permissions = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions]
            #expect(permissions as? Int == 0o600)
        }

        @Test func aDatabaseFromANewerVersionIsRefused() throws {
            _ = try SQLiteDictionaryStore(url: url)
            var handle: OpaquePointer?
            #expect(sqlite3_open(url.path, &handle) == SQLITE_OK)
            #expect(sqlite3_exec(handle, "PRAGMA user_version = 99", nil, nil, nil) == SQLITE_OK)
            sqlite3_close(handle)
            #expect(throws: SQLiteDictionaryError.self) { try SQLiteDictionaryStore(url: url) }
        }

        @Test func aPathThatCannotBeADatabaseFailsToOpen() throws {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            #expect(throws: SQLiteDictionaryError.self) { try SQLiteDictionaryStore(url: url) }
            let error = SQLiteDictionaryError(code: 14, message: "unable to open database file")
            #expect(error.description == "Dictionary database error 14: unable to open database file")
        }

        @Test func aliasesThatAreNotJSONReadAsNone() {
            #expect(SQLiteDictionaryStore.aliases(fromJSON: "oops").isEmpty)
            #expect(SQLiteDictionaryStore.aliases(fromJSON: SQLiteDictionaryStore.json(["a", "b"])) == ["a", "b"])
        }
    #endif
}

#if canImport(SQLite3)
    import SQLite3
#endif

@Suite struct DictionaryEntryTests {
    @Test func validationTrimsAndDropsEmptyAndRepeatedAliases() throws {
        let entry = try DictionaryEntry(
            term: "  Saoirse ", aliases: [" seersha", "SEERSHA", "", "saoirse", "sir sha", "?"], replacement: "  "
        ).validated()
        #expect(entry.term == "Saoirse")
        #expect(entry.aliases == ["seersha", "sir sha"])
        #expect(entry.replacement == nil)
        #expect(entry.written == "Saoirse")
        #expect(DictionaryEntry(term: "a", replacement: "b").written == "b")
    }

    @Test func errorsReadAsSentences() {
        #expect(DictionaryError.emptyTerm.description == "Enter a word or phrase.")
        #expect(DictionaryError.tooLong("x").description == "Keep each field under 100 characters.")
        #expect(DictionaryError.duplicate("Zoë").description == "“Zoë” is already in the dictionary.")
        #expect(DictionaryTransferError.unreadable.description == "This file is not a dictionary Reecho can read.")
        #expect(
            DictionaryTransferError.newerFormat(2).description
                == "This file was exported by a newer version of Reecho.")
    }
}

@Suite struct DictionaryTransferTests {
    @Test func exportAndImportRoundTrip() throws {
        let source = InMemoryDictionaryStore([
            DictionaryEntry(term: "Saoirse", aliases: ["seersha"]),
            DictionaryEntry(term: "my email", replacement: "me@example.com"), DictionaryEntry(term: "kubectl"),
        ])
        let data = try DictionaryTransfer.export(try source.allEntries())
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"version\" : 1"))
        #expect(!text.contains("\"id\""))
        let target = InMemoryDictionaryStore()
        let summary = try DictionaryTransfer.importing(data, into: target, at: date(7))
        #expect(summary == DictionaryImportSummary(added: 3))
        let imported = try target.allEntries()
        #expect(imported.map(\.term) == ["kubectl", "my email", "Saoirse"])
        #expect(imported.map(\.aliases) == [[], [], ["seersha"]])
        #expect(imported.map(\.replacement) == [nil, "me@example.com", nil])
        #expect(imported.allSatisfy { $0.createdAt == date(7) })
    }

    @Test func aPlainListAndCSVAreRead() throws {
        let csv = """
            term,sounds like,replacement
            Saoirse,seersha; sir sha
            kubectl

            "Acme, Inc.",,"Acme ""Rockets"", Inc."
            ???
            """
        let entries = try DictionaryTransfer.parse(Data(csv.utf8))
        #expect(entries.map(\.term) == ["Saoirse", "kubectl", "Acme, Inc."])
        #expect(entries[0].aliases == ["seersha", "sir sha"])
        #expect(entries[2].replacement == "Acme \"Rockets\", Inc.")
        let store = InMemoryDictionaryStore()
        #expect(
            try DictionaryTransfer.importing(Data(csv.utf8), into: store)
                == DictionaryImportSummary(added: 3, skipped: 1))
    }

    @Test func importingMergesIntoExistingEntries() throws {
        let existing = DictionaryEntry(term: "Saoirse", aliases: ["seersha"], createdAt: date(0))
        let store = InMemoryDictionaryStore([existing, DictionaryEntry(term: "kubectl", createdAt: date(0))])
        let file = "saoirse,sir sha;seersha,Saoirse R.\nKUBECTL\nVercel"
        let summary = try DictionaryTransfer.importing(Data(file.utf8), into: store, at: date(9))
        #expect(summary == DictionaryImportSummary(added: 1, updated: 1, skipped: 1))
        let merged = try #require(try store.entries(matching: "saoirse").first)
        #expect(merged.id == existing.id)
        #expect(merged.term == "Saoirse")
        #expect(merged.aliases == ["seersha", "sir sha"])
        #expect(merged.replacement == "Saoirse R.")
        #expect(merged.modifiedAt == date(9))
        #expect(try store.allEntries().count == 3)
    }

    @Test func otherJSONAndNewerFilesAreRefused() {
        #expect(throws: DictionaryTransferError.unreadable) { try DictionaryTransfer.parse(Data("{\"a\":1}".utf8)) }
        let newer = "{\"version\": 2, \"entries\": []}"
        #expect(throws: DictionaryTransferError.newerFormat(2)) { try DictionaryTransfer.parse(Data(newer.utf8)) }
        #expect(throws: DictionaryTransferError.unreadable) {
            try DictionaryTransfer.importing(Data("{".utf8), into: InMemoryDictionaryStore())
        }
    }
}

/// A dictionary that cannot be read.
private struct BrokenStore: DictionaryStore {
    struct Unreadable: Error {}
    func entries(matching query: String) throws -> [DictionaryEntry] { throw Unreadable() }
    func save(_ entry: DictionaryEntry) throws -> DictionaryEntry { throw Unreadable() }
    func delete(_ id: UUID) throws {}
    func deleteAll() throws {}
}

/// An engine that writes what Parakeet wrote for a recording in the vocabulary eval.
private struct ScriptedEngine: SpeechEngine {
    let id = "scripted"
    let sampleRate: Double = 16_000
    let text: String
    func prepare() async throws {}
    func transcribe(_ samples: [Float]) async throws -> String { text }
}

@Suite struct VocabularyStageTests {
    private let speech = PipelinePayload(
        samples: Signal.speech(duration: 1, sampleRate: 16_000), sampleRate: 16_000)

    @Test func theDefaultGraphHasNoVocabularyStageWithoutADictionary() {
        let engine = ScriptedEngine(text: "")
        #expect(!Pipeline.dictation(engine: engine).map(\.stage.id).contains(VocabularyStage.stageID))
        let slots = Pipeline.dictation(engine: engine, vocabulary: InMemoryDictionaryStore())
        #expect(slots.last?.stage.id == VocabularyStage.stageID)
        #expect(slots.last?.isOptional == true)
    }

    /// The check that a vocabulary stage which does nothing cannot pass: the same engine output
    /// must come out different with the dictionary than without it, and the change must be reported.
    @Test func theDictionaryChangesWhatThePipelineWrites() async throws {
        let engine = ScriptedEngine(text: "the login is handled by Superbase on tail scale")
        let store = InMemoryDictionaryStore([DictionaryEntry(term: "Supabase"), DictionaryEntry(term: "Tailscale")])
        let without = try await Pipeline(Pipeline.dictation(engine: engine)).run(speech)
        let with = try await Pipeline(Pipeline.dictation(engine: engine, vocabulary: store)).run(speech)
        #expect(without.payload.text == "The login is handled by Superbase on tail scale.")
        #expect(without.payload.vocabularyReplacements.isEmpty)
        #expect(with.payload.text == "The login is handled by Supabase on Tailscale.")
        #expect(with.payload.vocabularyReplacements.map(\.written) == ["Supabase", "Tailscale"])
        #expect(with.payload.vocabularyReplacements.map(\.kind) == [.similar, .exact])
        #expect(with.reports.last?.stageID == VocabularyStage.stageID)
        #expect(with.reports.last?.outcome == .completed)
    }

    @Test func anEditAppliesToTheNextRecording() async throws {
        let store = InMemoryDictionaryStore()
        let pipeline = try Pipeline(
            Pipeline.dictation(engine: ScriptedEngine(text: "Ask Seersha."), vocabulary: store))
        #expect(try await pipeline.run(speech).payload.text == "Ask Seersha.")
        try store.save(DictionaryEntry(term: "Saoirse", aliases: ["seersha"]))
        #expect(try await pipeline.run(speech).payload.text == "Ask Saoirse.")
    }

    @Test func aDictionaryThatCannotBeReadCostsNoTranscriptAndIsReported() async throws {
        let pipeline = try Pipeline(
            Pipeline.dictation(engine: ScriptedEngine(text: "Ask Seersha."), vocabulary: BrokenStore()))
        let result = try await pipeline.run(speech)
        #expect(result.payload.text == "Ask Seersha.")
        guard case .fellBack = result.reports.last?.outcome else {
            Issue.record("the vocabulary stage did not report its failure")
            return
        }
    }

    @Test func aLanguageWithoutAWordListGetsExactMatchesOnly() async throws {
        let store = InMemoryDictionaryStore([DictionaryEntry(term: "Supabase"), DictionaryEntry(term: "Tailscale")])
        let stage = VocabularyStage(store: store)
        let said = "Superbase et tail scale"
        #expect(
            try await stage.process(PipelinePayload(text: said, language: "fr-FR")).text == "Superbase et Tailscale")
        #expect(try await stage.process(PipelinePayload(text: said, language: "en-GB")).text == "Supabase et Tailscale")
        #expect(try await stage.process(PipelinePayload(text: said)).text == "Supabase et Tailscale")
    }

    @Test func silenceStaysEmptyAndTheTranscriberPassesTheDictionaryOn() async throws {
        let store = InMemoryDictionaryStore([DictionaryEntry(term: "Supabase")])
        let stage = VocabularyStage(store: BrokenStore())
        #expect(try await stage.process(PipelinePayload()).text == "")
        let transcriber = try PipelineTranscriber(engine: ScriptedEngine(text: "Superbase"), vocabulary: store)
        #expect(try await transcriber.transcribe(speech) == "Supabase.")
    }

    @Test func aPlainListMayStartWithTheWordWordAndAJSONArrayIsNotAList() throws {
        #expect(
            try DictionaryTransfer.parse(Data("word\nTerm\nVercel".utf8)).map(\.term) == ["word", "Term", "Vercel"])
        #expect(try DictionaryTransfer.parse(Data("term,sounds like\nVercel,versel".utf8)).map(\.term) == ["Vercel"])
        #expect(throws: DictionaryTransferError.self) { try DictionaryTransfer.parse(Data("[\"Vercel\"]".utf8)) }
        #expect(
            try DictionaryTransfer.parse(Data("[Project Atlas],project at las".utf8)).map(\.term) == ["[Project Atlas]"]
        )
    }
}

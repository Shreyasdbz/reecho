// Exercises the local snapshot and the finished dictation graph with snippets enabled.

import Foundation
import Testing

@testable import ReechoCore

@Suite struct SpokenSnippetTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var url: URL { folder.appendingPathComponent("snippets.json") }
    private var store: SpokenSnippetStore { SpokenSnippetStore(url: url) }

    private func transcribe(_ speech: String, snippets: SpokenSnippetStore?) async throws -> String {
        let dictionary = InMemoryDictionaryStore()
        try dictionary.save(DictionaryEntry(term: "hello", replacement: "goodbye"))
        let transcriber = try PipelineTranscriber(
            engine: FakeSpeechEngine(transcript: speech), vocabulary: dictionary, snippets: snippets)
        return try await transcriber.transcribe(
            PipelinePayload(samples: Signal.speech(duration: 0.5, sampleRate: 16_000)))
    }

    @Test func wholeCuePreservesVerbatimTextAndIsNotUsedByTheDefaultGraph() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let saved = "  hello there\nmeet at nine 🍵\n"
        try store.save([SpokenSnippet(name: "Email  Signature", text: saved)])
        let command = " INSERT  SNIPPET Email Signature. "
        #expect(try await transcribe(command, snippets: store) == saved)
        #expect(try await transcribe(command, snippets: nil) != saved)
    }

    @Test(arguments: [
        "Email signature.", "Please insert snippet email signature.", "Insert snippet email signature please.",
        "Insert snippet email signature?", "Insert snippet email signature. Thanks.",
        "She wrote “insert snippet email signature”", "insert snippet email\nsignature", "Insert snippet unknown.",
    ]) func nearMatchesStayOrdinaryDictation(_ speech: String) async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.save([SpokenSnippet(name: "email signature", text: "Never insert this on a near miss.")])
        #expect(try await transcribe(speech, snippets: store) == transcribe(speech, snippets: nil))
    }

    @Test func storageValidationDoesNotOverwriteSavedEntries() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(try store.entries().isEmpty)
        let first = SpokenSnippet(name: "  Coffee  Order  ", text: "flat white\nplease")
        try store.save([first])
        let saved = try store.entries()
        #expect(saved == [SpokenSnippet(id: first.id, name: "Coffee Order", text: first.text)])
        #expect(throws: SpokenSnippet.ValidationError.duplicateName) {
            try store.save([first, SpokenSnippet(name: "coffee order", text: "duplicate")])
        }
        #expect(throws: SpokenSnippet.ValidationError.invalidName) {
            try store.save([SpokenSnippet(name: "coffee!", text: "invalid")])
        }
        #expect(throws: SpokenSnippet.ValidationError.invalidText) {
            try store.save([SpokenSnippet(name: "coffee", text: "\n")])
        }
        #expect(try store.entries() == saved)
        try store.save([])
        #expect(try store.entries().isEmpty)
    }

    @Test func corruptSnippetsNeverCostTheTranscript() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.save([])
        try Data("not json".utf8).write(to: url)
        let command = "Insert snippet email signature."
        #expect(try await transcribe(command, snippets: store) == transcribe(command, snippets: nil))
    }
}

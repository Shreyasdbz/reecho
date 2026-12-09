// Checks a populated snippet library against the versioned corpus's reference text.

import Foundation
import ReechoCore
import Testing

@testable import ReechoEvals

@Suite struct SpokenSnippetEvalTests {
    @Test func ordinaryCorpusReferencesNeverExpand() async throws {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let corpus = try CorpusManifest.load(contentsOf: repo.appendingPathComponent("testing/corpus/manifest.json"))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = SpokenSnippetStore(url: folder.appendingPathComponent("snippets.json"))
        try store.save(
            ["email signature", "yes", "address", "hello", "thank you"].map {
                SpokenSnippet(name: $0, text: "UNEXPECTED EXPANSION")
            })
        let stage = SpokenSnippetStage(store: store)
        let positive = try await stage.process(PipelinePayload(text: "Insert snippet email signature."))
        #expect(positive.text == "UNEXPECTED EXPANSION")
        var expanded: [String] = []
        for recording in corpus.recordings where !recording.reference.isEmpty {
            let payload = PipelinePayload(text: recording.reference, language: recording.language)
            if try await stage.process(payload) != payload { expanded.append(recording.id) }
        }
        #expect(expanded.isEmpty)
    }
}

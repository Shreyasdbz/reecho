// The three user-selectable speech models and the per-recording engine snapshot.

import Foundation

/// Persisted selection. Existing installations and unknown preferences use Balanced.
public enum SpeechProfile: String, Sendable, CaseIterable {
    case fast, balanced, accurate

    public init(storedValue: String?) {
        self = storedValue.flatMap(Self.init(rawValue:)) ?? .balanced
    }

    public var title: String { rawValue.capitalized }
}

/// Resolves the active model once at the start of transcription. All segments of a recording
/// keep that model even when an independently prepared model becomes ready partway through.
public struct ProfileTranscriber: DictationTranscribing {
    private let engine: @MainActor @Sendable () -> any SpeechEngine
    private let language: @Sendable () -> String?
    private let vocabulary: (any DictionaryStore)?
    private let snippets: SpokenSnippetStore?

    public init(
        engine: @escaping @MainActor @Sendable () -> any SpeechEngine,
        language: @escaping @Sendable () -> String? = { nil }, vocabulary: (any DictionaryStore)? = nil,
        snippets: SpokenSnippetStore? = nil
    ) {
        self.engine = engine
        self.language = language
        self.vocabulary = vocabulary
        self.snippets = snippets
    }

    public func transcribe(_ recording: PipelinePayload) async throws -> String {
        let current = await engine()
        let transcriber = try PipelineTranscriber(
            engine: current, language: language, vocabulary: vocabulary, snippets: snippets)
        return try await transcriber.transcribe(recording)
    }
}

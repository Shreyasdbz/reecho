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
    private let formatter: @MainActor @Sendable () -> RuleFormatter
    private let cleanupProvider: (any CleanupProvider)?
    private let settings: @MainActor @Sendable () -> DictationPipelineSettings
    private let onReports: (@MainActor @Sendable ([StageReport]) -> Void)?

    public init(
        engine: @escaping @MainActor @Sendable () -> any SpeechEngine,
        language: @escaping @Sendable () -> String? = { nil }, vocabulary: (any DictionaryStore)? = nil,
        snippets: SpokenSnippetStore? = nil,
        formatter: @escaping @MainActor @Sendable () -> RuleFormatter = { RuleFormatter() },
        cleanupProvider: (any CleanupProvider)? = nil,
        settings: @escaping @MainActor @Sendable () -> DictationPipelineSettings = { .init() },
        onReports: (@MainActor @Sendable ([StageReport]) -> Void)? = nil
    ) {
        self.engine = engine
        self.language = language
        self.vocabulary = vocabulary
        self.snippets = snippets
        self.formatter = formatter
        self.cleanupProvider = cleanupProvider
        self.settings = settings
        self.onReports = onReports
    }

    public func transcribe(_ recording: PipelinePayload) async throws -> String {
        let current = await engine()
        let slots = await Pipeline.dictation(
            engine: current, formatter: formatter(), vocabulary: vocabulary, snippets: snippets,
            cleanupProvider: cleanupProvider, settings: settings())
        let transcriber = PipelineTranscriber(pipeline: try Pipeline(slots), language: language)
        let result = try await transcriber.result(for: recording)
        try Task.checkCancellation()
        await onReports?(result.reports)
        return result.payload.text
    }
}

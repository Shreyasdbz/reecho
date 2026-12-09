// Connects persisted model selection and the shared local transcription pipeline to the Mac app.

import Foundation
import ReechoCore
import ReechoParakeet

@MainActor
final class EngineHost {
    let models: SpeechProfileRuntime
    var engine: any SpeechEngine { models.engine }
    var status: SpeechEngineStatus { models.status }
    static let modelDirectory = ModelStore.defaultDirectory

    init(defaults: UserDefaults = .standard) {
        let key = "speechProfile"
        models = SpeechProfileRuntime(
            active: SpeechProfile(storedValue: defaults.string(forKey: key)),
            make: { profile, progress in profile.makeEngine(onProgress: progress) },
            persist: { defaults.set($0.rawValue, forKey: key) })
    }

    func transcriber(
        language: @escaping @Sendable () -> String? = { nil }, vocabulary: (any DictionaryStore)? = nil,
        snippets: SpokenSnippetStore? = nil,
        formatter: @escaping @MainActor @Sendable () -> RuleFormatter = { RuleFormatter() },
        cleanupProvider: (any CleanupProvider)? = nil,
        settings: @escaping @MainActor @Sendable () -> DictationPipelineSettings = { .init() },
        onReports: (@MainActor @Sendable ([StageReport]) -> Void)? = nil
    ) -> ProfileTranscriber {
        ProfileTranscriber(
            engine: { [models] in models.engine }, language: language, vocabulary: vocabulary, snippets: snippets,
            formatter: formatter, cleanupProvider: cleanupProvider, settings: settings, onReports: onReports)
    }

    func load() {
        Task { await models.prepare(models.active) }
    }

    static func size(of profile: SpeechProfile) -> String {
        ByteCountFormatter.string(fromByteCount: profile.manifest.totalByteCount, countStyle: .file)
    }

    static func installed(_ profile: SpeechProfile) -> Bool {
        let store = ModelStore(
            directory: modelDirectory,
            transport: URLSessionModelTransport(redirectDomains: ParakeetModel.redirectDomains))
        return store.hasFiles(of: profile.manifest)
    }
}

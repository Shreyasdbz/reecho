// SpeechEngine.swift
// The interface every speech-to-text engine implements, and the pipeline
// stage that calls it. The pipeline depends on this protocol only; concrete
// engines (Parakeet, later Whisper) live in their own packages.

/// A speech-to-text model.
public protocol SpeechEngine: Sendable {
    /// Stable identifier, for example `parakeet-tdt-v3`. Shown in settings and reports.
    var id: String { get }
    /// Sample rate the engine expects, in hertz.
    var sampleRate: Double { get }
    /// Makes the engine ready to transcribe: fetches and loads its model if that has not happened yet.
    /// Calling it again once loaded returns immediately. The app calls it at launch so the engine is warm.
    func prepare() async throws
    /// Transcribes mono samples at `sampleRate`. Prepares the engine first when needed.
    /// Must return an empty string for empty input.
    func transcribe(_ samples: [Float]) async throws -> String
    /// The longest audio the engine takes in one pass, in seconds, or `nil` when it has no limit.
    /// `SpeechEngineStage` cuts longer recordings at pauses and calls `transcribe` once per piece.
    var maximumDuration: Double? { get }
}

extension SpeechEngine {
    public var maximumDuration: Double? { nil }
}

/// Errors raised by `SpeechEngineStage`.
public enum SpeechEngineError: Error, Equatable {
    /// The payload was not resampled to the rate the engine expects.
    case sampleRateMismatch(expected: Double, actual: Double)
}

/// Pipeline stage that turns the payload's audio into text.
///
/// A payload without audio, which is what edge trimming leaves of a silent recording, yields empty
/// text without calling the engine, so a silent recording can never produce words.
///
/// A recording longer than the engine's `maximumDuration` is cut at pauses by `SpeechSegmenter` and
/// transcribed piece by piece, in order; the transcripts are joined with single spaces. Each piece
/// then starts and ends in a pause like a short dictation, instead of at whatever instant a fixed
/// window inside the engine would end on.
public struct SpeechEngineStage: Stage {
    public static let stageID = "speech-engine"
    public let id = SpeechEngineStage.stageID
    public let engine: any SpeechEngine

    public init(engine: any SpeechEngine) {
        self.engine = engine
    }

    public func process(_ payload: PipelinePayload) async throws -> PipelinePayload {
        var payload = payload
        guard payload.containsAudio else {
            payload.text = ""
            return payload
        }
        guard payload.sampleRate == engine.sampleRate else {
            throw SpeechEngineError.sampleRateMismatch(expected: engine.sampleRate, actual: payload.sampleRate)
        }
        guard let limit = engine.maximumDuration, Double(payload.samples.count) > limit * payload.sampleRate else {
            payload.text = try await engine.transcribe(payload.samples)
            return payload
        }
        var transcripts: [String] = []
        let segmenter = SpeechSegmenter(maximumDuration: limit)
        for range in segmenter.segments(of: payload.samples, sampleRate: payload.sampleRate) {
            let transcript = try await engine.transcribe(Array(payload.samples[range]))
            if !transcript.isEmpty { transcripts.append(transcript) }
        }
        payload.text = transcripts.joined(separator: " ")
        return payload
    }
}

extension Pipeline {
    /// The default graph for a finished recording:
    /// resample → edge trim → speech engine → spoken snippets → rule formatter → vocabulary.
    /// - Parameter vocabulary: The personal dictionary. `nil` leaves the vocabulary stage out. The
    ///   stage is optional: a dictionary that cannot be read never costs the user the transcript.
    public static func dictation(
        engine: any SpeechEngine, trimmer: EdgeTrimmer = EdgeTrimmer(), formatter: RuleFormatter = RuleFormatter(),
        vocabulary: (any DictionaryStore)? = nil, snippets: SpokenSnippetStore? = nil,
        cleanupProvider: (any CleanupProvider)? = nil, settings: DictationPipelineSettings = .init()
    ) -> [StageSlot] {
        var stages = [
            StageSlot(ResampleStage(targetRate: engine.sampleRate)),
            StageSlot(EdgeTrimStage(trimmer: trimmer)),
            StageSlot(SpeechEngineStage(engine: engine)),
        ]
        if let snippets { stages.append(StageSlot(SpokenSnippetStage(store: snippets), isOptional: true)) }
        let formattingDictionary = settings.disabledSteps.contains(.dictionary) ? nil : vocabulary
        stages.append(StageSlot(RuleFormatterStage(formatter: formatter, dictionary: formattingDictionary)))
        if let cleanupProvider {
            stages.append(StageSlot(CleanupStage(provider: cleanupProvider, dictionary: vocabulary), isOptional: true))
        }
        if let vocabulary { stages.append(StageSlot(VocabularyStage(store: vocabulary), isOptional: true)) }
        return settings.apply(to: stages)
    }
}

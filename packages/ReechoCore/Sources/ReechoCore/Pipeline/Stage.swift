// Stage.swift
// The unit of work in the dictation pipeline. Each stage transforms a shared
// payload and can be switched off individually; the settings graph renders
// this same structure.

/// Data passed from stage to stage during one dictation.
public struct PipelinePayload: Sendable, Equatable {
    /// Mono audio samples in the range -1...1.
    public var samples: [Float]
    /// Sample rate of `samples` in hertz.
    public var sampleRate: Double
    /// The source already confirmed and bounded speech using context outside `samples`.
    var hasVerifiedSpeechBounds = false
    /// Text produced so far. Empty until a speech engine stage has run.
    public var text: String
    /// A snippet supplied its exact written text; formatting and dictionary rules must leave it intact.
    var hasVerbatimText = false
    /// The language being dictated (an identifier such as `en` or `pt-BR`), when it is known. Stages
    /// whose rules depend on the language read it; `nil` leaves the choice to each stage.
    public var language: String?
    /// What the personal dictionary changed in `text`. Set by `VocabularyStage`.
    public var vocabularyReplacements: [VocabularyReplacement] = []

    public init(samples: [Float] = [], sampleRate: Double = 16_000, text: String = "", language: String? = nil) {
        self.samples = samples
        self.sampleRate = sampleRate
        self.text = text
        self.language = language
    }
}

/// One step of the pipeline.
public protocol Stage: Sendable {
    /// Stable identifier, unique within a pipeline. Used in settings and timing reports.
    var id: String { get }
    /// Transforms the payload. Throwing aborts the run unless the stage is optional.
    func process(_ payload: PipelinePayload) async throws -> PipelinePayload
}

/// A stage together with how the pipeline should treat it.
public struct StageSlot: Sendable {
    public let stage: any Stage
    /// Disabled stages are skipped and reported as skipped.
    public var isEnabled: Bool
    /// When an optional stage throws, its input is passed on unchanged instead of failing the run.
    public var isOptional: Bool

    public init(_ stage: any Stage, isEnabled: Bool = true, isOptional: Bool = false) {
        self.stage = stage
        self.isEnabled = isEnabled
        self.isOptional = isOptional
    }
}

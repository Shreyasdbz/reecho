// AudioStages.swift
// The audio front of the dictation pipeline as stages:
// capture → resample (16 kHz mono) → edge trim.

/// Errors raised by the audio stages.
public enum AudioStageError: Error, Equatable {
    /// The payload's sample rate is zero or negative, so its samples cannot be interpreted.
    case invalidSampleRate(Double)
}

/// Puts a finished recording into the payload. The recording itself happens before the pipeline runs,
/// while the session is in the recording state; this stage is where it enters the graph.
public struct CaptureStage: Stage {
    public static let stageID = "capture"
    public let id = CaptureStage.stageID
    private let recording: @Sendable () async throws -> PipelinePayload

    /// - Parameter recording: Returns the recorded mono samples and their sample rate.
    public init(recording: @escaping @Sendable () async throws -> PipelinePayload) {
        self.recording = recording
    }

    public func process(_ payload: PipelinePayload) async throws -> PipelinePayload {
        let recorded = try await recording()
        var payload = payload
        payload.samples = recorded.samples
        payload.sampleRate = recorded.sampleRate
        payload.hasVerifiedSpeechBounds = recorded.hasVerifiedSpeechBounds
        return payload
    }
}

/// Converts the payload's samples to the engine sample rate.
public struct ResampleStage: Stage {
    public static let stageID = "resample"
    public let id = ResampleStage.stageID
    /// Sample rate produced, in hertz.
    public let targetRate: Double

    public init(targetRate: Double = Resampler.engineSampleRate) {
        self.targetRate = targetRate
    }

    public func process(_ payload: PipelinePayload) async throws -> PipelinePayload {
        guard payload.sampleRate > 0 else { throw AudioStageError.invalidSampleRate(payload.sampleRate) }
        var payload = payload
        payload.samples = Resampler.resample(payload.samples, from: payload.sampleRate, to: targetRate)
        payload.sampleRate = targetRate
        return payload
    }
}

/// Removes leading and trailing silence. A recording with no speech leaves the stage with no samples;
/// `PipelinePayload.containsAudio` is then false and a speech engine must produce no text for it.
public struct EdgeTrimStage: Stage {
    public static let stageID = "edge-trim"
    public let id = EdgeTrimStage.stageID
    public let trimmer: EdgeTrimmer

    public init(trimmer: EdgeTrimmer = EdgeTrimmer()) {
        self.trimmer = trimmer
    }

    public func process(_ payload: PipelinePayload) async throws -> PipelinePayload {
        guard payload.sampleRate > 0 else { throw AudioStageError.invalidSampleRate(payload.sampleRate) }
        guard !payload.hasVerifiedSpeechBounds else { return payload }
        var payload = payload
        payload.samples = trimmer.trim(payload.samples, sampleRate: payload.sampleRate)
        return payload
    }
}

extension Pipeline {
    /// The stages that turn a raw recording into engine input: resample, then edge trim.
    public static func audioPreprocessing(trimmer: EdgeTrimmer = EdgeTrimmer()) -> [StageSlot] {
        [StageSlot(ResampleStage()), StageSlot(EdgeTrimStage(trimmer: trimmer))]
    }
}

extension PipelinePayload {
    /// False when there is nothing to transcribe, for example after edge trimming a silent recording.
    public var containsAudio: Bool { !samples.isEmpty }

    /// Length of the audio in seconds.
    public var duration: Double { sampleRate > 0 ? Double(samples.count) / sampleRate : 0 }
}

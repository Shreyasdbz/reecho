// DictationSeams.swift
// What the dictation controller needs from the parts built around it: the
// transcription pipeline, text insertion and the transcript history. Each is a
// protocol with a stand-in, so the controller runs before they all exist.

import Observation

/// Turns a finished recording into text. ``PipelineTranscriber`` is the implementation.
public protocol DictationTranscribing: Sendable {
    /// - Returns: The transcript; empty when the recording holds no speech.
    func transcribe(_ recording: PipelinePayload) async throws -> String
}

/// Runs a recording through a pipeline and returns the text it produced.
public struct PipelineTranscriber: DictationTranscribing {
    private let pipeline: Pipeline

    public init(pipeline: Pipeline) {
        self.pipeline = pipeline
    }

    /// The default dictation graph around a speech engine (`Pipeline.dictation(engine:)`).
    public init(engine: any SpeechEngine) throws {
        self.init(pipeline: try Pipeline(Pipeline.dictation(engine: engine)))
    }

    public func transcribe(_ recording: PipelinePayload) async throws -> String {
        try await pipeline.run(recording).payload.text
    }
}

/// Stands in when no speech engine is connected: hears nothing, so every recording ends back at idle.
public struct UnavailableTranscriber: DictationTranscribing {
    public init() {}
    public func transcribe(_ recording: PipelinePayload) async throws -> String { "" }
}

/// Puts a transcript into the frontmost app. ``InsertionChain`` is the implementation.
public protocol DictationTextInserting: Sendable {
    func insert(_ text: String) async -> InsertionOutcome
}

extension InsertionChain: DictationTextInserting {
    public func insert(_ text: String) async -> InsertionOutcome {
        await insert(text, forcing: nil)
    }
}

/// Stands in until insertion is connected: inserts nothing and says so.
public struct UnavailableTextInserter: DictationTextInserting {
    public init() {}
    public func insert(_ text: String) async -> InsertionOutcome {
        InsertionOutcome(status: .failed, target: InsertionTarget())
    }
}

/// The seam for the history store (issue #10). The controller records every transcript here before
/// insertion is attempted, so a transcript whose insertion fails is still available.
@MainActor
public protocol TranscriptHistoryRecording: AnyObject {
    func record(_ transcript: String)
}

/// Stands in for the history store: remembers only the most recent transcript, in memory.
@MainActor
@Observable
public final class LastTranscriptStore: TranscriptHistoryRecording {
    /// The most recent transcript, whether or not it was inserted.
    public private(set) var last: String?

    public init() {}

    public func record(_ transcript: String) {
        last = transcript
    }
}

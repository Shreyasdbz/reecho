// DictationSeams.swift
// What the dictation controller needs from the parts built around it: the
// transcription pipeline, text insertion and the transcript history. Each is a
// protocol with a stand-in, so the controller runs before they all exist.

import Foundation
import Observation

/// Turns a finished recording into text. ``PipelineTranscriber`` is the implementation.
public protocol DictationTranscribing: Sendable {
    /// - Returns: The transcript; empty when the recording holds no speech.
    func transcribe(_ recording: PipelinePayload) async throws -> String
}

/// Runs a recording through a pipeline and returns the text it produced.
public struct PipelineTranscriber: DictationTranscribing {
    private let pipeline: Pipeline

    private let language: @Sendable () -> String?

    /// - Parameter language: Asked for each recording that does not carry a language: the language
    ///   the user dictates in, which the formatter needs for its language-dependent rules.
    public init(pipeline: Pipeline, language: @escaping @Sendable () -> String? = { nil }) {
        self.pipeline = pipeline
        self.language = language
    }

    /// The default dictation graph around a speech engine (`Pipeline.dictation(engine:)`).
    /// - Parameter vocabulary: The personal dictionary applied to every transcript, if any.
    public init(
        engine: any SpeechEngine, language: @escaping @Sendable () -> String? = { nil },
        vocabulary: (any DictionaryStore)? = nil, snippets: SpokenSnippetStore? = nil,
        formatter: RuleFormatter = RuleFormatter()
    ) throws {
        self.init(
            pipeline: try Pipeline(
                Pipeline.dictation(engine: engine, formatter: formatter, vocabulary: vocabulary, snippets: snippets)),
            language: language)
    }

    public func transcribe(_ recording: PipelinePayload) async throws -> String {
        try await result(for: recording).payload.text
    }

    /// Runs the pipeline and returns the transcript along with its stage timings.
    func result(for recording: PipelinePayload) async throws -> PipelineResult {
        var recording = recording
        if recording.language == nil { recording.language = language() }
        return try await pipeline.run(recording)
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

/// The seam for the history store. The controller records every transcript here before insertion is
/// attempted and reports the outcome afterwards, so a transcript whose insertion fails, or is cut
/// off by a crash, is still available. ``TranscriptHistory`` is the implementation.
@MainActor
public protocol TranscriptHistoryRecording: AnyObject {
    /// Stores the transcript. It must be safe before this returns: insertion starts right after.
    /// - Returns: A token for ``finish(_:outcome:)``; `nil` when the transcript could not be stored.
    @discardableResult
    func record(_ transcript: String) -> UUID?
    /// Records how the insertion of a recorded transcript ended.
    func finish(_ id: UUID?, outcome: InsertionOutcome)
}

/// A history that remembers only the most recent transcript, in memory: for tests and previews.
@MainActor
@Observable
public final class LastTranscriptStore: TranscriptHistoryRecording {
    /// The most recent transcript, whether or not it was inserted.
    public private(set) var last: String?
    /// The outcome reported for the most recent transcript; `nil` until its insertion ends.
    public private(set) var lastOutcome: InsertionOutcome?

    public init() {}

    @discardableResult
    public func record(_ transcript: String) -> UUID? {
        last = transcript
        lastOutcome = nil
        return nil
    }

    public func finish(_ id: UUID?, outcome: InsertionOutcome) {
        lastOutcome = outcome
    }
}

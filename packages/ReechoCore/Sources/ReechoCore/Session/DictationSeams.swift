// DictationSeams.swift
// What the dictation controller needs from the parts built around it: a
// speech engine, text insertion and the transcript history. Each is a
// protocol with a stand-in, so the controller runs before they all exist.

import Observation

/// The seam for the speech engine (issue #7): turns a finished recording into text.
public protocol DictationTranscribing: Sendable {
    /// - Returns: The transcript; empty when the recording holds no speech.
    func transcribe(_ recording: PipelinePayload) async throws -> String
}

/// Stands in until a speech engine exists: hears nothing, so every recording ends back at idle.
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

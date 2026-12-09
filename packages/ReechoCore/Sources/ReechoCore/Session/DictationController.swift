// DictationController.swift
// Owns the session state machine and runs the side effects of its
// transitions. Hotkey events arrive here; the UI renders from `state`.
// Audio capture, the speech engine, insertion and the history plug in through
// protocols (`DictationAudioCapture` here, the rest in DictationSeams.swift).

import Foundation
import Observation

/// The seam for audio capture (issue #6). The controller calls it as the
/// session enters and leaves `recording`; the capture implementation is built
/// separately and passed to ``DictationController/init(capture:)``.
@MainActor
public protocol DictationAudioCapture {
    /// Starts capturing. Throwing fails the session with the error's description.
    func beginCapture() throws
    /// Stops capturing and hands the audio to the pipeline.
    /// - Returns: `false` when nothing usable was captured; the session then returns to idle.
    func endCapture() -> Bool
    /// Stops capturing and throws the audio away.
    func discardCapture()
}

/// Stands in until audio capture exists: records nothing, so every dictation ends back at idle.
public struct UnavailableAudioCapture: DictationAudioCapture {
    public init() {}
    public func beginCapture() {}
    public func endCapture() -> Bool { false }
    public func discardCapture() {}
}

/// Drives one dictation at a time from events.
@MainActor
@Observable
public final class DictationController {
    public private(set) var session = DictationSession()

    /// Called after every transition, for logging and for keeping the hotkey listener in step.
    @ObservationIgnored public var onTransition: ((DictationTransition) -> Void)?
    /// Called after audio capture starts successfully, never for supplied text or Paste Last.
    @ObservationIgnored public var onCaptureStarted: (() -> Void)?
    /// Called with the outcome of every insertion, for logging and the insertion matrix.
    @ObservationIgnored public var onInsertion: ((InsertionOutcome) -> Void)?
    /// Called for the current session's delivery of transcribed audio, not for paste-last or supplied text.
    @ObservationIgnored public var onRecordedInsertion: ((InsertionOutcome) -> Void)?

    @ObservationIgnored private let capture: any DictationAudioCapture
    @ObservationIgnored private let transcriber: any DictationTranscribing
    @ObservationIgnored private let inserter: any DictationTextInserting
    @ObservationIgnored private let history: any TranscriptHistoryRecording
    /// Counts dictations, so work that outlives its dictation cannot act on the next one.
    @ObservationIgnored private var dictation = 0
    @ObservationIgnored private var skipsCapture = false

    /// Whether the dictation under way records audio. `false` while a paste-last or scripted
    /// insertion runs; `onTransition` reads it to leave out what only a recording needs.
    public var capturesAudio: Bool { !skipsCapture }

    public init(
        capture: any DictationAudioCapture = UnavailableAudioCapture(),
        transcriber: any DictationTranscribing = UnavailableTranscriber(),
        inserter: any DictationTextInserting = UnavailableTextInserter(),
        history: any TranscriptHistoryRecording = LastTranscriptStore()
    ) {
        self.capture = capture
        self.transcriber = transcriber
        self.inserter = inserter
        self.history = history
    }

    /// The current state; the UI renders from this only.
    public var state: DictationState { session.state }

    /// Applies an event and runs the side effects of the transition.
    /// - Returns: `false` when the event is not valid in the current state; nothing happens then.
    @discardableResult
    public func handle(_ event: DictationEvent) -> Bool {
        let before = session.state
        guard session.handle(event) else { return false }
        if event == .startRequested { dictation += 1 }
        onTransition?(DictationTransition(from: before, event: event, to: session.state))
        guard !skipsCapture else { return true }

        switch (before, event) {
        case (.idle, .startRequested):
            do {
                try capture.beginCapture()
                onCaptureStarted?()
            } catch {
                handle(.failure(reason: String(describing: error)))
            }
        case (.recording, .stopRequested):
            if !capture.endCapture() {
                handle(.cancelRequested)
            }
        case (.recording, .cancelRequested), (.recording, .failure):
            capture.discardCapture()
        default:
            break
        }
        return true
    }

    /// Transcribes a finished recording and inserts the result. The audio capture calls this while the
    /// session is processing; a recording that arrives in any other state is ignored.
    public func process(recording: PipelinePayload) async {
        guard state == .processing else { return }
        let current = dictation
        let transcript: String
        do {
            transcript = try await transcriber.transcribe(recording)
        } catch {
            if current == dictation { handle(.failure(reason: "Transcription failed: \(error)")) }
            return
        }
        guard current == dictation else { return }
        await deliver(transcript: transcript, recorded: true)
    }

    /// Inserts a transcript while the session is processing. The transcript is recorded in the history
    /// first, so it survives whatever happens to the insertion, and the outcome is recorded after it. An empty transcript returns to idle.
    /// - Parameter inserter: Replaces the controller's inserter for this transcript (used by the insertion matrix).
    public func deliver(transcript: String, using inserter: (any DictationTextInserting)? = nil) async {
        await deliver(transcript: transcript, using: inserter, recorded: false)
    }

    private func deliver(
        transcript: String, using inserter: (any DictationTextInserting)? = nil, recorded: Bool
    ) async {
        guard state == .processing else { return }
        guard !transcript.isEmpty else {
            handle(.cancelRequested)
            return
        }
        let entry = history.record(transcript)
        let outcome = await insert(transcript, using: inserter, recorded: recorded)
        history.finish(entry, outcome: outcome)
    }

    /// Takes the session from processing through inserting to idle or failed.
    private func insert(
        _ transcript: String, using inserter: (any DictationTextInserting)?, recorded: Bool = false
    ) async -> InsertionOutcome {
        handle(.transcriptReady)
        let current = dictation
        let outcome = await (inserter ?? self.inserter).insert(transcript)
        onInsertion?(outcome)
        guard current == dictation, state == .inserting else { return outcome }
        if recorded { onRecordedInsertion?(outcome) }
        if let reason = outcome.failureReason {
            handle(.failure(reason: reason))
        } else {
            handle(.insertionFinished)
        }
        return outcome
    }

    /// Inserts a transcript that is already in the history (paste-last), as a session of its own so it
    /// cannot overlap a dictation. Nothing new is recorded; `entry` is marked inserted when this
    /// succeeds and keeps its earlier outcome when it does not.
    /// - Returns: The outcome, or `nil` when a dictation is under way or the transcript is empty.
    @discardableResult
    public func reinsert(
        transcript: String, entry: UUID?, using inserter: (any DictationTextInserting)? = nil
    ) async -> InsertionOutcome? {
        guard state.isResting, !transcript.isEmpty else { return nil }
        handle(.reset)
        skipsCapture = true
        handle(.startRequested)
        handle(.stopRequested)
        skipsCapture = false
        let outcome = await insert(transcript, using: inserter)
        if outcome.isInserted { history.finish(entry, outcome: outcome) }
        return outcome
    }

    /// Runs a dictation from text that already exists, without recording: the session goes through the
    /// same states as a spoken dictation. Does nothing unless the session is idle or failed.
    public func dictate(transcript: String, using inserter: (any DictationTextInserting)? = nil) async {
        handle(.reset)
        guard state == .idle else { return }
        skipsCapture = true
        handle(.startRequested)
        handle(.stopRequested)
        skipsCapture = false
        await deliver(transcript: transcript, using: inserter)
    }
}

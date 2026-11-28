// MicrophoneCheck.swift
// Wiring for the "Test microphone" menu item: records from the default input,
// runs the whole dictation pipeline (resample, trim, speech engine, formatter)
// and shows what was heard and the transcript. The logic is in ReechoCore;
// this file only connects it to the menu.

import Observation
import ReechoCore

@MainActor
@Observable
final class MicrophoneCheck {
    private(set) var isRecording = false
    /// Smoothed input level while recording, 0...1.
    private(set) var level: Float = 0
    /// Result of the last check, or why it could not run.
    private(set) var message: String?
    /// Transcript of the last check, when the pipeline ran.
    private(set) var transcript: String?

    private let engine: any SpeechEngine

    private let recorder = MicrophoneRecorder()
    private var meter = LevelMeter()

    init(engine: any SpeechEngine) {
        self.engine = engine
    }

    func toggle() {
        if isRecording { stop() } else { start() }
    }

    private func start() {
        message = nil
        transcript = nil
        Task {
            guard await MicrophoneRecorder.requestPermission() || !MicrophoneRecorder.hasInputDevice else {
                message = MicrophoneError.permissionDenied.message
                return
            }
            do {
                try recorder.start { level in
                    Task { @MainActor in self.show(level) }
                }
                meter.reset()
                isRecording = true
            } catch {
                message = (error as? MicrophoneError)?.message ?? error.localizedDescription
            }
        }
    }

    /// Stops a running test and discards what it recorded.
    func cancel() {
        guard isRecording else { return }
        isRecording = false
        level = 0
        _ = recorder.stop()
    }

    private func stop() {
        isRecording = false
        level = 0
        guard let recording = recorder.stop() else { return }
        Task {
            do {
                message = "Transcribing…"
                let processed = try await Pipeline(Pipeline.dictation(engine: engine)).run(recording).payload
                message = RecordingSummary(recording: recording, processed: processed).description
                transcript = SpeechEngineStatus.transcriptDescription(processed.text)
            } catch {
                message = "Transcription failed: \(SpeechEngineStatus.failure(error).description)"
            }
        }
    }

    private func show(_ blockLevel: AudioLevel) {
        guard isRecording else { return }
        level = meter.update(with: blockLevel)
    }
}

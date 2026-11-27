// MicrophoneCheck.swift
// Wiring for the "Test microphone" menu item: records from the default input,
// runs the audio preprocessing stages and shows what they found. The logic is
// in ReechoCore; this file only connects it to the menu.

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

    private let recorder = MicrophoneRecorder()
    private var meter = LevelMeter()

    func toggle() {
        if isRecording { stop() } else { start() }
    }

    private func start() {
        message = nil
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

    private func stop() {
        isRecording = false
        level = 0
        guard let recording = recorder.stop() else { return }
        Task {
            do {
                let processed = try await Pipeline(Pipeline.audioPreprocessing()).run(recording).payload
                message = RecordingSummary(recording: recording, processed: processed).description
            } catch {
                message = "Audio processing failed: \(error)"
            }
        }
    }

    private func show(_ blockLevel: AudioLevel) {
        guard isRecording else { return }
        level = meter.update(with: blockLevel)
    }
}

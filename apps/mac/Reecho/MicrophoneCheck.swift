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
    private enum Phase { case idle, requestingPermission, recording, transcribing }
    private var phase = Phase.idle {
        didSet { if (phase == .idle) != (oldValue == .idle) { onBusyChange?() } }
    }
    var isRecording: Bool { phase == .recording }
    var isBusy: Bool { phase != .idle }
    /// Smoothed input level while recording, 0...1.
    private(set) var level: Float = 0
    /// Result of the last check, or why it could not run.
    private(set) var message: String?
    /// Transcript of the last check, when the pipeline ran.
    private(set) var transcript: String?

    @ObservationIgnored var onBusyChange: (() -> Void)?
    @ObservationIgnored private var work: Task<Void, Never>?
    private let engine: @MainActor () -> any SpeechEngine

    private let recorder = MicrophoneRecorder()
    private var meter = LevelMeter()

    init(engine: @escaping @MainActor () -> any SpeechEngine) {
        self.engine = engine
    }

    func toggle() {
        if isRecording { stop() } else { start() }
    }

    private func start() {
        guard !isBusy else { return }
        phase = .requestingPermission
        message = nil
        transcript = nil
        work = Task {
            let allowed = await MicrophoneRecorder.requestPermission()
            guard !Task.isCancelled else { return }
            guard allowed || !MicrophoneRecorder.hasInputDevice else {
                phase = .idle
                message = MicrophoneError.permissionDenied.message
                return
            }
            do {
                try recorder.start { level in
                    Task { @MainActor in self.show(level) }
                }
                meter.reset()
                phase = .recording
            } catch {
                phase = .idle
                message = (error as? MicrophoneError)?.message ?? error.localizedDescription
            }
        }
    }

    /// Stops a running test and discards what it recorded.
    func cancel() {
        // The user may leave General while the permission prompt is still open.
        guard phase == .recording || phase == .requestingPermission else { return }
        work?.cancel()
        if isRecording { _ = recorder.stop() }
        level = 0
        phase = .idle
    }

    private func stop() {
        level = 0
        guard let recording = recorder.stop() else {
            phase = .idle
            return
        }
        phase = .transcribing
        let engine = engine()
        message = "Transcribing…"
        work = Task {
            defer { phase = .idle }
            do {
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

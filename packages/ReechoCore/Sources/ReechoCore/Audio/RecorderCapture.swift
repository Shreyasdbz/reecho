// RecorderCapture.swift
// Connects a recorder to the dictation controller's audio capture seam:
// starts it when a dictation starts recording and hands the finished
// recording on when it stops. It also passes the live input level on to the
// pill and cuts the lead-in that could hold the start sound.

/// Something that records audio. `MicrophoneRecorder` is the implementation.
public protocol RecordingSource: AnyObject {
    /// Starts recording. `onLevel` is called, on any thread, with the level of each captured block.
    func startRecording(onLevel: @escaping @Sendable (AudioLevel) -> Void) throws
    /// Stops and returns what was recorded, or `nil` when nothing was being recorded.
    func stopRecording() -> PipelinePayload?
}

@MainActor
public final class RecorderCapture: DictationAudioCapture {
    private let source: any RecordingSource
    /// Receives each finished recording that contains audio; normally ``DictationController/process(recording:)``.
    public var onRecording: ((PipelinePayload) -> Void)?

    /// Receives the level of each captured block, on the audio thread.
    public var onLevel: (@Sendable (AudioLevel) -> Void)?
    /// Seconds to cut from the start of each recording, asked when a recording ends. The app sets it
    /// to the length of the start sound, so a microphone that hears the speakers cannot record it.
    public var leadIn: () -> Double = { 0 }

    public init(source: any RecordingSource) {
        self.source = source
    }

    public func beginCapture() throws {
        let onLevel = onLevel
        try source.startRecording { onLevel?($0) }
    }

    public func endCapture() -> Bool {
        guard let recorded = source.stopRecording() else { return false }
        let recording = recorded.droppingFirst(seconds: leadIn())
        guard recording.containsAudio else { return false }
        onRecording?(recording)
        return true
    }

    public func discardCapture() {
        _ = source.stopRecording()
    }
}

extension PipelinePayload {
    /// The payload without its first `seconds` of audio; empty when it is no longer than that.
    public func droppingFirst(seconds: Double) -> PipelinePayload {
        guard seconds > 0, sampleRate > 0 else { return self }
        var trimmed = self
        trimmed.samples = Array(samples.dropFirst(Int((seconds * sampleRate).rounded())))
        return trimmed
    }
}

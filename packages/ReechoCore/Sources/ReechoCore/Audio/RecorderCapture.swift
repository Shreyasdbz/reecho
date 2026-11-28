// RecorderCapture.swift
// Connects a recorder to the dictation controller's audio capture seam:
// starts it when a dictation starts recording and hands the finished
// recording on when it stops.

/// Something that records audio. `MicrophoneRecorder` is the implementation.
public protocol RecordingSource: AnyObject {
    func startRecording() throws
    /// Stops and returns what was recorded, or `nil` when nothing was being recorded.
    func stopRecording() -> PipelinePayload?
}

@MainActor
public final class RecorderCapture: DictationAudioCapture {
    private let source: any RecordingSource
    /// Receives each finished recording that contains audio; normally ``DictationController/process(recording:)``.
    public var onRecording: ((PipelinePayload) -> Void)?

    public init(source: any RecordingSource) {
        self.source = source
    }

    public func beginCapture() throws {
        try source.startRecording()
    }

    public func endCapture() -> Bool {
        guard let recording = source.stopRecording(), recording.containsAudio else { return false }
        onRecording?(recording)
        return true
    }

    public func discardCapture() {
        _ = source.stopRecording()
    }
}

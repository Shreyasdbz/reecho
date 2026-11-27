// RecordingSummary.swift
// What audio preprocessing did to a recording, in numbers and as one line of
// text. Used by the microphone check in the app and by diagnostics.

/// The effect of resampling and edge trimming on one recording.
public struct RecordingSummary: Sendable, Equatable {
    /// Length of the raw recording in seconds.
    public let recordedDuration: Double
    /// Length left after edge trimming in seconds; 0 when no speech was found.
    public let speechDuration: Double
    /// Loudest sample of the raw recording in dBFS.
    public let peakDecibels: Float

    /// - Parameters:
    ///   - recording: The payload as captured.
    ///   - processed: The same payload after the audio preprocessing stages.
    public init(recording: PipelinePayload, processed: PipelinePayload) {
        recordedDuration = recording.duration
        speechDuration = processed.duration
        peakDecibels = AudioLevel(samples: recording.samples).peakDecibels
    }

    /// One line for display, for example "Heard 2.1 s of speech in a 3.4 s recording (peak -12 dBFS)".
    public var description: String {
        func seconds(_ value: Double) -> String { "\((value * 10).rounded() / 10) s" }
        guard speechDuration > 0 else { return "No speech detected in a \(seconds(recordedDuration)) recording" }
        return "Heard \(seconds(speechDuration)) of speech in a \(seconds(recordedDuration)) recording "
            + "(peak \(Int(peakDecibels.rounded())) dBFS)"
    }
}

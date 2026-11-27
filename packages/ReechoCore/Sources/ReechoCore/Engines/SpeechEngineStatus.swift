// SpeechEngineStatus.swift
// Whether the speech engine can be used yet, and the one line the app shows
// for it: download progress, loading, ready, or why it failed.

/// The state of the speech engine as the app shows it.
public enum SpeechEngineStatus: Sendable, Equatable {
    /// The model is being verified, downloaded or loaded. `progress` is `nil` until the first report.
    case preparing(progress: ModelInstallProgress?)
    /// The model is loaded and stays in memory.
    case ready
    /// The engine could not be prepared. `message` is for display.
    case failed(message: String)

    /// The status after `error` stopped the engine from being prepared.
    public static func failure(_ error: any Error) -> SpeechEngineStatus {
        if let error = error as? ModelStoreError { return .failed(message: error.message) }
        if error is CancellationError { return .failed(message: "Loading the speech model was cancelled.") }
        return .failed(message: "Could not load the speech model: \(error)")
    }

    /// One line for display.
    public var description: String {
        switch self {
        case .preparing(let progress?) where progress.phase == .downloading:
            let megabytes = { (bytes: Int64) in Int((Double(bytes) / 1_000_000).rounded()) }
            return "Downloading speech model: \(megabytes(progress.completedByteCount)) of "
                + "\(megabytes(progress.totalByteCount)) MB"
        case .preparing: return "Loading speech model…"
        case .ready: return "Speech model ready"
        case .failed(let message): return message
        }
    }

    /// Transcript line for display after a recording went through the dictation pipeline.
    public static func transcriptDescription(_ text: String) -> String {
        text.isEmpty ? "Transcript: (no text)" : "Transcript: \(text)"
    }
}

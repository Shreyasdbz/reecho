// Runs whisper.cpp locally on the verified multilingual Whisper large-v3-turbo weights.

import Foundation
import ReechoCore
import whisper

enum WhisperError: Error, Equatable, CustomStringConvertible {
    case loading, inference, unverifiedEncoder

    var description: String {
        switch self {
        case .loading: "Whisper could not open its model. Try loading it again."
        case .inference: "Whisper could not transcribe this recording."
        case .unverifiedEncoder: "Remove the extra Core ML encoder from the Whisper model folder and try again."
        }
    }
}

/// Owns one native context. Its actor serializes all calls into whisper.cpp.
final class WhisperContext {
    let pointer: OpaquePointer
    let detector: OpaquePointer

    // Configure whisper.cpp's process-wide logger exactly once, before creating a context.
    private static let quietLogs: Void = whisper_log_set({ _, _, _ in }, nil)

    init(file: URL) throws {
        // The official Apple build automatically opens an adjacent Core ML encoder if one exists.
        // This profile pins the GGML weights only; silently loading a second encoder would bypass verification.
        let sibling = file.deletingLastPathComponent().appendingPathComponent(
            file.deletingPathExtension().lastPathComponent + "-encoder.mlmodelc")
        guard !FileManager.default.fileExists(atPath: sibling.path) else { throw WhisperError.unverifiedEncoder }
        // The library logs detected languages, model paths and diagnostics to stderr by default.
        // The app reports model and inference errors through its own health UI.
        _ = Self.quietLogs
        guard let context = whisper_init_from_file_with_params(file.path, whisper_context_default_params()) else {
            throw WhisperError.loading
        }
        var options = whisper_vad_default_context_params()
        options.use_gpu = false
        let vad = file.deletingLastPathComponent().appendingPathComponent("ggml-silero-v6.2.0.bin")
        guard let detector = whisper_vad_init_from_file_with_params(vad.path, options) else {
            whisper_free(context)
            throw WhisperError.loading
        }
        self.detector = detector
        pointer = context
    }

    deinit {
        whisper_vad_free(detector)
        whisper_free(pointer)
    }

    /// Gate complete utterances. Never cut a quiet word or a pause out of a recording we accept.
    func containsSpeech(_ samples: [Float]) throws -> Bool {
        var options = whisper_vad_default_params()
        options.min_speech_duration_ms = 96
        let segments = samples.withUnsafeBufferPointer {
            whisper_vad_segments_from_samples(detector, options, $0.baseAddress, Int32($0.count))
        }
        guard let segments else { throw WhisperError.inference }
        defer { whisper_vad_free_segments(segments) }
        return whisper_vad_segments_n_segments(segments) > 0
    }
}

actor WhisperEngine: SpeechEngine {
    nonisolated let id = "whisper-cpp-large-v3-turbo"
    nonisolated let sampleRate = 16_000.0
    nonisolated let maximumDuration: Double? = 30
    private let store: ModelStore
    private let onProgress: @Sendable (ModelInstallProgress) -> Void
    private var context: WhisperContext?
    private var installing: Task<URL, any Error>?

    init(store: ModelStore, onProgress: @escaping @Sendable (ModelInstallProgress) -> Void) {
        self.store = store
        self.onProgress = onProgress
    }

    func prepare() async throws {
        guard context == nil else { return }
        let install =
            installing
            ?? Task { [store, onProgress] in
                try await store.install(SpeechProfile.accurate.manifest, onProgress: onProgress)
            }
        installing = install
        defer { installing = nil }
        let directory = try await install.value
        if context == nil {
            context = try WhisperContext(file: directory.appendingPathComponent("ggml-large-v3-turbo.bin"))
        }
    }

    func transcribe(_ samples: [Float]) async throws -> String {
        guard !samples.isEmpty else { return "" }
        try await prepare()
        try Task.checkCancellation()
        guard let context else { throw WhisperError.loading }
        guard try context.containsSpeech(samples) else { return "" }
        var params = whisper_full_default_params(WHISPER_SAMPLING_BEAM_SEARCH)
        params.no_context = true
        params.print_progress = false
        params.print_realtime = false
        params.print_timestamps = false
        params.print_special = false
        params.suppress_nst = true
        params.translate = false
        params.language = nil  // auto-detect; a null language lets decoding proceed in the detected language.
        params.abort_callback = { _ in withUnsafeCurrentTask { $0?.isCancelled ?? false } }
        let result = samples.withUnsafeBufferPointer {
            whisper_full(context.pointer, params, $0.baseAddress, Int32($0.count))
        }
        try Task.checkCancellation()
        guard result == 0 else { throw WhisperError.inference }
        let segments = (0..<whisper_full_n_segments(context.pointer)).compactMap { index in
            whisper_full_get_segment_text(context.pointer, index).map { String(cString: $0) }
        }
        return Self.transcript(segments)
    }

    /// Whisper can emit a musical or punctuation symbol on instrumental audio that passes VAD.
    /// An utterance needs a spoken word or number in any script before it can be inserted.
    static func transcript(_ segments: [String]) -> String {
        let text = segments.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        return text.rangeOfCharacter(from: .alphanumerics) == nil ? "" : text
    }
}

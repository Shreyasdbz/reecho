// Pinned speech model descriptors shared by the app and its evaluation harness.

import Foundation
import ReechoCore

extension SpeechProfile {
    /// Name of the recognizer shown before switching.
    public var modelName: String {
        self == .accurate ? "Whisper large-v3-turbo" : "Parakeet TDT 0.6B v3"
    }

    /// User-facing description of the compute and language tradeoff.
    public var detail: String {
        switch self {
        case .fast: "Uses the GPU for a quicker response. Shares its multilingual model with Balanced."
        case .balanced: "Uses the Neural Engine for everyday dictation in 25 European languages."
        case .accurate:
            "Whisper spends longer decoding each phrase. A local speech detector filters out background sound."
        }
    }

    /// Source repository for the recognition weights.
    public var repository: String { self == .accurate ? "ggerganov/whisper.cpp" : ParakeetModel.repository }
    /// Immutable revision of the recognition weights.
    public var revision: String {
        self == .accurate ? "5359861c739e955e79d9a303bcbc70fb988958b1" : ParakeetModel.revision
    }

    /// Every runtime weight, including the small speech detector for Accurate.
    public var manifest: ModelManifest {
        guard self == .accurate else { return ParakeetModel.manifest }
        let sources: [(String, String, String, String, Int64)] = [
            (
                repository, revision, "ggml-large-v3-turbo.bin",
                "1fc70f774d38eb169993ac391eea357ef47c88757ef72ee5943879b7e8e2bc69", 1_624_555_275
            ),
            (
                "ggml-org/whisper-vad", "9ffd54a1e1ee413ddf265af9913beaf518d1639b", "ggml-silero-v6.2.0.bin",
                "2aa269b785eeb53a82983a20501ddf7c1d9c48e33ab63a41391ac6c9f7fb6987", 885_098
            ),
        ]
        return ModelManifest(
            id: "whisper-large-v3-turbo-\(revision.prefix(8))",
            files: sources.compactMap { repo, ref, path, digest, size in
                URL(string: "https://\(ParakeetModel.host)/\(repo)/resolve/\(ref)/\(path)").map {
                    ModelFile(path: path, url: $0, sha256: digest, byteCount: size)
                }
            })
    }

    /// Creates a cold engine. The caller prepares it before making it the active model.
    public func makeEngine(
        store: ModelStore = ModelStore(
            directory: ModelStore.defaultDirectory,
            transport: URLSessionModelTransport(redirectDomains: ParakeetModel.redirectDomains)),
        onProgress: @escaping @Sendable (ModelInstallProgress) -> Void = { _ in }
    ) -> any SpeechEngine {
        switch self {
        case .fast: ParakeetEngine(store: store, useGPUEncoder: true, onProgress: onProgress)
        case .balanced: ParakeetEngine(store: store, onProgress: onProgress)
        case .accurate: WhisperEngine(store: store, onProgress: onProgress)
        }
    }
}

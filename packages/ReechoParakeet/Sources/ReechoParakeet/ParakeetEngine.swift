// ParakeetEngine.swift
// Parakeet TDT v3 behind the SpeechEngine protocol. The model is installed
// and verified by ReechoCore's ModelStore, loaded once from that directory
// and kept in memory, so only the first use pays the load. FluidAudio is used
// for inference only; its loaders and its downloader are never called.

import CoreML
import FluidAudio
import Foundation
import ReechoCore

/// How long the parts of `ParakeetEngine.prepare()` took.
public struct ParakeetLoadTimings: Sendable, Equatable {
    /// Checking the files on disk against the manifest, including any download.
    public let install: Duration
    /// Loading the Core ML models, including Core ML's own device-specific compilation on first use.
    public let load: Duration
    /// One inference on silence, so the first real transcription does not pay first-run costs.
    public let warmUp: Duration
}

/// Why the installed model could not be loaded.
public enum ParakeetEngineError: Error, Equatable {
    /// `parakeet_vocab.json` does not map token ids to tokens.
    case invalidVocabulary
}

/// Parakeet TDT v3 (25 European languages) running on Core ML.
public actor ParakeetEngine: SpeechEngine {
    public nonisolated let id: String
    private let useGPUEncoder: Bool
    public nonisolated let sampleRate: Double = 16_000
    /// The model takes 15 s (240 000 samples) in one pass. FluidAudio 0.15.5 decodes anything longer in
    /// windows at a fixed stride, each from a fresh decoder state, and a window that starts or ends inside
    /// a phrase can come back truncated or empty. `SpeechEngineStage` therefore cuts long recordings at
    /// pauses, and no call made through the pipeline reaches that path.
    public nonisolated let maximumDuration: Double? = 15

    /// Parakeet rejects input shorter than this; shorter recordings are padded with silence.
    static let minimumSampleCount = 16_000

    private let store: ModelStore
    private let manifest: ModelManifest
    private let onProgress: @Sendable (ModelInstallProgress) -> Void
    private var manager: AsrManager?
    private var loading: Task<AsrManager, any Error>?
    /// Timings of the load that made the engine ready, or `nil` before that.
    public private(set) var loadTimings: ParakeetLoadTimings?

    /// - Parameters:
    ///   - store: Where the model is kept. Defaults to Application Support with HTTPS download.
    ///   - manifest: The files to install and load.
    ///   - useGPUEncoder: Requests the GPU for the encoder; model weights stay identical.
    ///   - onProgress: Called while the model is verified or downloaded.
    public init(
        store: ModelStore = ModelStore(
            directory: ModelStore.defaultDirectory,
            transport: URLSessionModelTransport(redirectDomains: ParakeetModel.redirectDomains)),
        manifest: ModelManifest = ParakeetModel.manifest, useGPUEncoder: Bool = false,
        onProgress: @escaping @Sendable (ModelInstallProgress) -> Void = { _ in }
    ) {
        self.id = useGPUEncoder ? "parakeet-tdt-v3-gpu" : "parakeet-tdt-v3"
        self.useGPUEncoder = useGPUEncoder
        self.store = store
        self.manifest = manifest
        self.onProgress = onProgress
    }

    /// Whether the model is loaded and held in memory.
    public var isReady: Bool { manager != nil }

    public func prepare() async throws {
        _ = try await loadedManager()
    }

    public func transcribe(_ samples: [Float]) async throws -> String {
        guard !samples.isEmpty else { return "" }
        let manager = try await loadedManager()
        return try await Self.transcribe(Self.padded(samples), with: manager)
    }

    /// Releases the model. The next `prepare()` or `transcribe` loads it again.
    public func unload() {
        manager = nil
        loadTimings = nil
    }

    /// The samples, followed by silence when there are fewer than the model accepts.
    static func padded(_ samples: [Float]) -> [Float] {
        guard samples.count < minimumSampleCount else { return samples }
        return samples + [Float](repeating: 0, count: minimumSampleCount - samples.count)
    }

    /// Returns the loaded model, loading it when needed. Concurrent callers share one load, and a
    /// failed load is forgotten so the next call tries again.
    private func loadedManager() async throws -> AsrManager {
        if let manager { return manager }
        if let loading { return try await loading.value }
        let task = Task { [store, manifest, useGPUEncoder, onProgress] in
            try await Self.load(manifest, from: store, useGPUEncoder: useGPUEncoder, onProgress: onProgress)
        }
        loading = Task { try await task.value.manager }
        defer { loading = nil }
        let loaded = try await task.value
        manager = loaded.manager
        loadTimings = loaded.timings
        return loaded.manager
    }

    private static func load(
        _ manifest: ModelManifest, from store: ModelStore, useGPUEncoder: Bool,
        onProgress: @escaping @Sendable (ModelInstallProgress) -> Void
    ) async throws -> (manager: AsrManager, timings: ParakeetLoadTimings) {
        let clock = ContinuousClock()
        let start = clock.now
        let directory = try await store.install(manifest, onProgress: onProgress)
        let installed = clock.now
        let manager = AsrManager(models: try models(in: directory, useGPUEncoder: useGPUEncoder))
        let loaded = clock.now
        _ = try await transcribe([Float](repeating: 0, count: minimumSampleCount), with: manager)
        let timings = ParakeetLoadTimings(
            install: start.duration(to: installed), load: installed.duration(to: loaded),
            warmUp: loaded.duration(to: clock.now))
        return (manager, timings)
    }

    /// Loads the Core ML models and the vocabulary straight from `directory`. FluidAudio's own
    /// loaders are not used because they download what they do not find.
    private static func models(in directory: URL, useGPUEncoder: Bool) throws -> AsrModels {
        func model(_ name: String, _ units: MLComputeUnits) throws -> MLModel {
            let configuration = MLModelConfiguration()
            configuration.computeUnits = units
            return try MLModel(
                contentsOf: directory.appendingPathComponent("\(name).mlmodelc"), configuration: configuration)
        }
        let vocabularyData = try Data(contentsOf: directory.appendingPathComponent("parakeet_vocab.json"))
        let tokens = try JSONDecoder().decode([String: String].self, from: vocabularyData)
        var vocabulary: [Int: String] = [:]
        for (key, token) in tokens {
            guard let id = Int(key) else { throw ParakeetEngineError.invalidVocabulary }
            vocabulary[id] = token
        }
        // Both profiles run the preprocessor on CPU; only Fast requests GPU execution for the encoder.
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuAndNeuralEngine
        return AsrModels(
            encoder: try model("Encoder", useGPUEncoder ? .cpuAndGPU : .cpuAndNeuralEngine),
            preprocessor: try model("Preprocessor", .cpuOnly),
            decoder: try model("Decoder", .cpuAndNeuralEngine),
            joint: try model("JointDecisionv3", .cpuAndNeuralEngine),
            configuration: configuration,
            vocabulary: vocabulary, version: .v3)
    }

    private static func transcribe(_ samples: [Float], with manager: AsrManager) async throws -> String {
        // A fresh decoder state per recording: dictations are independent utterances.
        var state = try TdtDecoderState()
        return try await manager.transcribe(samples, decoderState: &state).text
    }
}

// Pinned local speaker segmentation and clustering for explicitly selected meeting recordings.
import CoreML
import FluidAudio
import Foundation
import ReechoCore

/// On-device speaker estimation for a single Studio recording.
public enum MeetingSpeakerModel {
    /// The four Core ML components and the matching speaker clustering parameters.
    public static let manifest: ModelManifest = {
        let root =
            "https://huggingface.co/FluidInference/speaker-diarization-coreml/resolve/7eab74f3463c736418d0eb10296261ae581146c9/"
        let files: [(String, String, Int64)] = [
            (
                "Embedding.mlmodelc/analytics/coremldata.bin",
                "8d6706436639b53830b4dbe8aaf9c9a843f7f582d63e16f3cb8bb7c6ccd58682", 243
            ),
            (
                "Embedding.mlmodelc/coremldata.bin", "4a705bac27d151d9642f37609296042a15602a42253039e0921dc9e75da7e004",
                704
            ),
            (
                "Embedding.mlmodelc/metadata.json", "1854371eb6b438fb8aeac96afb45c999af7902581c06afdfcd7ff3cb1ce66be5",
                2_818
            ),
            (
                "Embedding.mlmodelc/model.mil", "22fa958aef72a561c21f874a07cbdcd30fdf40ee961c0bc2fb67c119273b46d3",
                78_432
            ),
            (
                "Embedding.mlmodelc/weights/weight.bin",
                "99356b2985b8d43880a657024d941d450b38820451ccff903f76ed4e52d1868b", 13_412_288
            ),
            (
                "FBank.mlmodelc/analytics/coremldata.bin",
                "0e8bd3a8b82ac123580989f490e4d9245127c535857630b543311268accc3f0a", 243
            ),
            ("FBank.mlmodelc/coremldata.bin", "57ac436bb0671cbb5527a339134d695f752eb77f7a18966b93c6835335595759", 853),
            ("FBank.mlmodelc/metadata.json", "2623785f5d186893b82d01e84aa33a7704ef763c3309e02055f22dc9d871ce9a", 3_409),
            ("FBank.mlmodelc/model.mil", "27aaeb21569e81bdbe2eef87789f50a37cfea800039bd134448a9417de2f30ed", 15_667),
            (
                "FBank.mlmodelc/weights/weight.bin", "9e83fdd3ea78064b078069e4d9141603c61c47a27fd19e7e3142ff7476f8db36",
                1_776_896
            ),
            (
                "PldaRho.mlmodelc/analytics/coremldata.bin",
                "8940ea6044dbcbefa22da8cc41e0b485e1fb5ed89aecaf37c6e0c483a97ddcd7", 243
            ),
            (
                "PldaRho.mlmodelc/coremldata.bin", "4d9741477f721c79b09fcdfe455110c4b7d4272e2de3496bf1729d966d3ee418",
                763
            ),
            (
                "PldaRho.mlmodelc/metadata.json", "b314cf25a93e46b4076883a6f5a2f8848b73c3851bd9d36074d067f35a1c7945",
                2_749
            ),
            ("PldaRho.mlmodelc/model.mil", "83aee2e5310d19b5f202aea97d07a0e12102556d1b32ef3ed08b36f7f9725041", 7_613),
            (
                "PldaRho.mlmodelc/weights/weight.bin",
                "80f7d229202636d372428c90596f11a91545f07da77259f07153aaf225914a36", 200_192
            ),
            (
                "Segmentation.mlmodelc/analytics/coremldata.bin",
                "64265f8e7ad41a5f68d630c15288c2499cca5892ad49e20096819cdeac004cdb", 243
            ),
            (
                "Segmentation.mlmodelc/coremldata.bin",
                "ea51481b8bd3e496ad3cf16f066ddaa37f20e8772eaac76b3393c28de20e06bc", 812
            ),
            (
                "Segmentation.mlmodelc/metadata.json",
                "88dbf0b07208fe142e1729c2b4c974ad3599fcb2ae5d5f18fce782b225384124", 3_410
            ),
            (
                "Segmentation.mlmodelc/model.mil", "d37e4ce30b406a6b34f765f769b9baed3178cc0c2b2e299c641daa43a052dd3f",
                43_063
            ),
            (
                "Segmentation.mlmodelc/weights/weight.bin",
                "c3189a64946c75bc24fcb98afe89ad78c52bdbadfdf65e857fb1b81e2cc9fbb2", 5_959_360
            ),
            ("plda-parameters.json", "38ee28d4269c076cef254ee760bbd811f0738a92e0f01f9699ad372828c5de8f", 89_416),
        ]
        return ModelManifest(
            id: "meeting-speakers-community-7eab74f3",
            files: files.compactMap { path, digest, size in
                URL(string: root + path).map { ModelFile(path: path, url: $0, sha256: digest, byteCount: size) }
            })
    }()

    /// Install and verify the pinned model files after the user enables speaker detection.
    public static func prepare() async throws -> URL {
        try await ModelStore(
            directory: ModelStore.defaultDirectory,
            transport: URLSessionModelTransport(redirectDomains: ParakeetModel.redirectDomains)
        ).install(manifest)
    }

    /// Prepare only after consent, save the result, and propagate cancellation into the bounded reader.
    public static func analyze(entry: MemoEntry, store: MemoStore, replacing snapshot: [MeetingTurn]? = nil)
        async throws -> [MeetingTurn]
    {
        let models = try await prepare()
        let worker = Task.detached(priority: .utility) {
            let result = try await estimate(entry: entry, store: store, models: models)
            try Task.checkCancellation()
            return try store.saveSpeakerTurns(result, for: entry.id, replacing: snapshot)
        }
        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    /// Resolve voices across the complete recording before assigning numbers in order of appearance.
    public static func estimate(entry: MemoEntry, store: MemoStore, models: URL) async throws -> [MeetingTurn] {
        try await estimate(entry: entry, store: store, models: models, configure: { _ in }, filterUnsupported: true)
    }

    static func estimate(
        entry: MemoEntry, store: MemoStore, models: URL,
        configure: (inout OfflineDiarizerConfig) -> Void, filterUnsupported: Bool
    ) async throws -> [MeetingTurn] {
        let source = try store.readAudio(entry, MeetingRecordingSamples.init)
        guard source.sampleCount > 0 else { return [] }
        try Task.checkCancellation()
        var config = OfflineDiarizerConfig.default
        config.postProcessing.exclusiveSegments = false
        // Keep speech from participants who mostly talk over another voice.
        config.embedding.excludeOverlap = false
        // Community-1 specifies a Euclidean cut on unit vectors. FluidAudio 0.15.5
        // accepts cosine similarity here and converts it back to Euclidean distance.
        let distance = OfflineDiarizerConfig.Clustering.community.threshold
        config.clustering.threshold = 1 - distance * distance / 2
        config.segmentation.stepRatio = 0.1
        config.zeroVoteReembed.enabled = true
        configure(&config)
        let manager = OfflineDiarizerManager(config: config)
        manager.initialize(models: try loadModels(at: models))
        return try await withTaskCancellationHandler {
            do {
                let result = try await manager.process(audioSource: source, audioLoadingSeconds: 0)
                try Task.checkCancellation()
                let duration = Double(source.sampleCount) / 16_000
                var speakers: [String: Int] = [:]
                let turns: [MeetingTurn] = result.segments.sorted {
                    ($0.startTimeSeconds, $0.speakerId) < ($1.startTimeSeconds, $1.speakerId)
                }.compactMap { segment in
                    guard segment.startTimeSeconds.isFinite, segment.endTimeSeconds.isFinite else { return nil }
                    let start = max(0, Double(segment.startTimeSeconds))
                    let end = min(duration, Double(segment.endTimeSeconds))
                    guard start < end, !segment.speakerId.isEmpty else { return nil }
                    let number = speakers[segment.speakerId] ?? speakers.count + 1
                    speakers[segment.speakerId] = number
                    return MeetingTurn(speaker: number, start: start, end: end)
                }
                return filterUnsupported ? MeetingTurn.supportedEstimates(turns) : turns
            } catch OfflineDiarizationError.noSpeechDetected {
                try Task.checkCancellation()
                return []
            }
        } onCancel: {
            source.cancel()
        }
    }

    // Load only the verified local artifacts. FluidAudio's convenience loader can download missing files.
    private static func loadModels(at directory: URL) throws -> OfflineDiarizerModels {
        func model(_ name: String, using units: MLComputeUnits = .all) throws -> MLModel {
            try Task.checkCancellation()
            let config = MLModelConfiguration()
            config.computeUnits = units
            return try MLModel(contentsOf: directory.appending(path: name + ".mlmodelc"), configuration: config)
        }

        struct Parameters: Decodable {
            struct Tensor: Decodable {
                let dataBase64: Data
            }
            let tensors: [String: Tensor]
        }

        let data = try Data(contentsOf: directory.appending(path: "plda-parameters.json"))
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let parameters = try decoder.decode(Parameters.self, from: data)
        guard let bytes = parameters.tensors["psi"]?.dataBase64, bytes.count == 128 * MemoryLayout<Float>.size else {
            throw OfflineDiarizationError.processingFailed("Invalid speaker model parameters.")
        }
        let psi = bytes.withUnsafeBytes { raw in
            (0..<128).map { Double(raw.loadUnaligned(fromByteOffset: $0 * MemoryLayout<Float>.size, as: Float.self)) }
        }
        return try OfflineDiarizerModels(
            segmentationModel: model("Segmentation"), fbankModel: model("FBank", using: .cpuOnly),
            embeddingModel: model("Embedding"), pldaRhoModel: model("PldaRho"), pldaPsi: psi, compilationDuration: 0)
    }
}

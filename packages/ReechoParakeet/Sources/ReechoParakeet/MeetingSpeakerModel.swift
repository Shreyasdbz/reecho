// Pinned local speaker segmentation and clustering for explicitly selected meeting recordings.
import AVFoundation
import FluidAudio
import Foundation
import ReechoCore

public enum MeetingSpeakerModel {
    public static let manifest: ModelManifest = {
        let root =
            "https://huggingface.co/FluidInference/speaker-diarization-coreml/resolve/7eab74f3463c736418d0eb10296261ae581146c9/"
        let files: [(String, String, Int64)] = [
            (
                "pyannote_segmentation.mlmodelc/analytics/coremldata.bin",
                "b379db0541b35344a34bb7540783ae704c11599bbed5aa8bbbda11c20ad215ee", 243
            ),
            (
                "pyannote_segmentation.mlmodelc/coremldata.bin",
                "4a450ea1b053b9eb7eef0cab6971018076600840c7e246d064e7c5387f456c98", 316
            ),
            (
                "pyannote_segmentation.mlmodelc/metadata.json",
                "44e1fa36d6abafacf688beccad99f7569394248d8bb41545829997c67668c08c", 1763
            ),
            (
                "pyannote_segmentation.mlmodelc/model.mil",
                "97f2dec6f83e80bf4247b98e13c2dde19f92c05820ef08068bbf554488d70bdd", 29490
            ),
            (
                "pyannote_segmentation.mlmodelc/weights/weight.bin",
                "0266f4ad4d843ecf31ef9220ad6b80616b3ec64a4404b64f3ea0371554e236ec", 5_734_720
            ),
            (
                "wespeaker_v2.mlmodelc/analytics/coremldata.bin",
                "d2b1fcde6121aea3ff0e14c1dc50d09dacb0314a2e89156353c31804230a422f", 243
            ),
            (
                "wespeaker_v2.mlmodelc/coremldata.bin",
                "6feb2472a71fa9d8a84020c85206138a4f6261c565c9884bf518d59dd5838da7", 359
            ),
            (
                "wespeaker_v2.mlmodelc/metadata.json",
                "ddc4858b4051254098015cd0b97080149839d697faf7b036f933190e70b26758", 2738
            ),
            (
                "wespeaker_v2.mlmodelc/model.mil", "2850f775d6ba659f01f616fed77ce6a45a25de3eb7e4bf3a4b07b658be4e13dd",
                706900
            ),
            (
                "wespeaker_v2.mlmodelc/weights/weight.bin",
                "34004f6798d35cad7071e2fdc67e63faaa782f53697e1cb49bcb452cf81ae151", 7_243_904
            ),
        ]
        return ModelManifest(
            id: "meeting-speakers-7eab74f3",
            files: files.compactMap { path, digest, size in
                URL(string: root + path).map { ModelFile(path: path, url: $0, sha256: digest, byteCount: size) }
            })
    }()

    public static func prepare() async throws -> URL {
        try await ModelStore(
            directory: ModelStore.defaultDirectory,
            transport: URLSessionModelTransport(redirectDomains: ParakeetModel.redirectDomains)
        ).install(manifest)
    }

    /// Prepare only after consent, save the result, and propagate cancellation into the bounded reader.
    public static func analyze(entry: MemoEntry, store: MemoStore) async throws -> [MeetingTurn] {
        let models = try await prepare()
        let worker = Task.detached(priority: .utility) {
            let result = try estimate(entry: entry, store: store, models: models)
            try Task.checkCancellation()
            try store.saveSpeakerTurns(result, for: entry.id)
            return result
        }
        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    /// Runs inference in bounded windows. The manager and anonymous speaker mapping belong to this recording.
    public static func estimate(entry: MemoEntry, store: MemoStore, models: URL) throws -> [MeetingTurn] {
        let manager = DiarizerManager()
        manager.initialize(
            models: try DiarizerModels.load(
                localSegmentationModel: models.appending(path: "pyannote_segmentation.mlmodelc"),
                localEmbeddingModel: models.appending(path: "wespeaker_v2.mlmodelc")))
        let audio = try store.readAudio(entry) { try AVAudioFile(forReading: $0) }
        let rate = audio.processingFormat.sampleRate
        guard rate == 16_000, let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: 480_000)
        else { throw MemoError.invalidAudio }
        var speakers: [String: Int] = [:]
        var turns: [MeetingTurn] = []
        while audio.framePosition < audio.length {
            try Task.checkCancellation()
            let start = Double(audio.framePosition) / rate
            try audio.read(into: buffer)
            guard buffer.frameLength > 0 else { throw MemoError.invalidAudio }
            let audioEnd = Double(audio.framePosition) / rate
            let samples = PCMBuffer.monoSamples(buffer)
            let result = try manager.performCompleteDiarization(samples, atTime: start)
            for segment in result.segments.sorted(by: { $0.startTimeSeconds < $1.startTimeSeconds }) {
                let lower = max(start, Double(segment.startTimeSeconds))
                let upper = min(audioEnd, Double(segment.endTimeSeconds))
                guard lower.isFinite, upper.isFinite, lower < upper, !segment.speakerId.isEmpty else { continue }
                let number = speakers[segment.speakerId] ?? speakers.count + 1
                speakers[segment.speakerId] = number
                turns.append(MeetingTurn(speaker: number, start: lower, end: upper))
            }
        }
        return turns
    }
}

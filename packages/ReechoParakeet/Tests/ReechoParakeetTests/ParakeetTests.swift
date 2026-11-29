// ParakeetTests.swift
// Model-free checks of the pinned manifest and the engine's contract, plus
// real-model tests that only run when REECHO_REAL_MODEL=1 (they download
// about 460 MB on first use and are never run in CI).

import Foundation
import ReechoCore
import ReechoEvals
import Testing

@testable import ReechoParakeet

/// Fails every download, so a test proves no network is touched.
private struct NoNetwork: ModelTransport {
    struct Refused: Error {}
    func fetch(
        _ url: URL, resumingAt offset: Int64, into destination: URL, limit: Int64,
        onBytes: @escaping @Sendable (Int64) -> Void
    ) async throws {
        throw Refused()
    }
}

private func offlineStore() -> ModelStore {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    return ModelStore(directory: directory, transport: NoNetwork(), maximumAttempts: 1)
}

@Suite struct ParakeetModelTests {
    @Test func manifestPinsEveryFileToOneRevisionOnOneHost() {
        let manifest = ParakeetModel.manifest
        #expect(manifest.files.count == 21)
        #expect(manifest.totalByteCount == 483_105_645)
        #expect(manifest.id.hasSuffix(String(ParakeetModel.revision.prefix(8))))
        for file in manifest.files {
            #expect(file.url.scheme == "https")
            #expect(file.url.host == "huggingface.co")
            #expect(file.url.path.contains("/resolve/\(ParakeetModel.revision)/"))
            #expect(file.url.path.hasSuffix(file.path))
            #expect(file.sha256.count == 64)
            #expect(file.byteCount > 0)
        }
        #expect(Set(manifest.files.map(\.path)).count == manifest.files.count)
    }

    @Test func manifestHoldsEveryModelTheEngineLoads() {
        let paths = Set(ParakeetModel.manifest.files.map(\.path))
        for model in ["Preprocessor", "Encoder", "Decoder", "JointDecisionv3"] {
            #expect(paths.contains("\(model).mlmodelc/model.mil"))
            #expect(paths.contains("\(model).mlmodelc/coremldata.bin"))
        }
        #expect(paths.contains("parakeet_vocab.json"))
    }
}

@Suite struct ParakeetEngineTests {
    @Test func emptyAudioGivesNoTextWithoutLoadingTheModel() async throws {
        let engine = ParakeetEngine(store: offlineStore())
        #expect(try await engine.transcribe([]) == "")
        #expect(await engine.isReady == false)
        #expect(engine.sampleRate == 16_000)
        #expect(engine.id == "parakeet-tdt-v3")
    }

    @Test func failedInstallIsReportedAndCanBeRetried() async {
        let engine = ParakeetEngine(store: offlineStore())
        for _ in 0..<2 {
            await #expect(throws: ModelStoreError.self) { try await engine.prepare() }
        }
        #expect(await engine.isReady == false)
        #expect(await engine.loadTimings == nil)
    }

    @Test func shortAudioIsPaddedToTheModelMinimum() {
        #expect(ParakeetEngine.padded([0.5, 0.5]).count == 16_000)
        #expect(ParakeetEngine.padded([0.5, 0.5]).prefix(3) == [0.5, 0.5, 0])
        #expect(ParakeetEngine.padded([Float](repeating: 0.1, count: 20_000)).count == 20_000)
    }
}

private let realModel = ProcessInfo.processInfo.environment["REECHO_REAL_MODEL"] == "1"

@Suite(.enabled(if: realModel, "set REECHO_REAL_MODEL=1 to download and run the real model"), .serialized)
struct ParakeetRealModelTests {
    private static let engine = ParakeetEngine()

    /// Speaks `text` with the system voice and loads the result.
    private func spoken(_ text: String) throws -> PipelinePayload {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).aiff")
        defer { try? FileManager.default.removeItem(at: url) }
        let say = Process()
        say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        say.arguments = ["-o", url.path, text]
        try say.run()
        say.waitUntilExit()
        return try PCMBuffer.load(contentsOf: url)
    }

    @Test func transcribesSynthesizedSpeechThroughTheDictationGraph() async throws {
        let reference = "Please send the quarterly report to the whole team before Friday."
        let pipeline = try Pipeline(Pipeline.dictation(engine: Self.engine))
        let result = try await pipeline.run(try spoken(reference))
        #expect(WordErrorRate.score(reference: reference, hypothesis: result.payload.text) <= 0.1)
        #expect(await Self.engine.isReady)
    }

    @Test func silenceAndNoiseFloorGiveNoText() async throws {
        let pipeline = try Pipeline(Pipeline.dictation(engine: Self.engine))
        let silence = PipelinePayload(samples: [Float](repeating: 0, count: 48_000 * 3), sampleRate: 48_000)
        #expect(try await pipeline.run(silence).payload.text == "")
    }

    @Test func staysLoadedBetweenTranscriptionsAndReloadsAfterUnload() async throws {
        try await Self.engine.prepare()
        let timings = await Self.engine.loadTimings
        _ = try await Self.engine.transcribe([Float](repeating: 0, count: 8_000))
        #expect(await Self.engine.loadTimings == timings)
        await Self.engine.unload()
        #expect(await Self.engine.isReady == false)
        try await Self.engine.prepare()
        #expect(await Self.engine.isReady)
    }
}

@Suite struct SpeechProfileModelTests {
    @Test func musicalSymbolsAloneAreNotDictatedWords() {
        #expect(WhisperEngine.transcript([" ¶", "¶ "]) == "")
        #expect(WhisperEngine.transcript([" 2026! "]) == "2026!")
        #expect(WhisperEngine.transcript([" 你好", "世界。"]) == "你好世界。")
    }

    @Test func accurateCannotLoadAnUnpinnedCompanionEncoder() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(
            at: directory.appendingPathComponent("ggml-large-v3-turbo-encoder.mlmodelc"),
            withIntermediateDirectories: true)
        #expect(throws: WhisperError.unverifiedEncoder) {
            try WhisperContext(file: directory.appendingPathComponent("ggml-large-v3-turbo.bin"))
        }
    }

    @Test func everyProfileUsesPinnedWeightsAndTheExpectedEngineConfiguration() async throws {
        let store = offlineStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        var ids: Set<String> = []
        for profile in SpeechProfile.allCases {
            let manifest = profile.manifest
            let engine = profile.makeEngine(store: store)
            #expect(!profile.detail.isEmpty)
            #expect(!profile.modelName.isEmpty)
            #expect(ids.insert(engine.id).inserted)
            #expect(manifest.totalByteCount > 0)
            #expect(
                manifest.files.allSatisfy {
                    $0.url.scheme == "https" && $0.url.host == "huggingface.co" && $0.sha256.count == 64
                        && ($0.url.path.contains("/resolve/\(profile.revision)/")
                            || $0.url.path.contains("/whisper-vad/resolve/9ffd54a1e1ee413ddf265af9913beaf518d1639b/"))
                })
            #expect(try await engine.transcribe([]) == "")
            await #expect(throws: ModelStoreError.self) { try await engine.prepare() }
        }
        #expect(SpeechProfile.accurate.manifest.totalByteCount == 1_625_440_373)
        #expect(SpeechProfile.fast.manifest == SpeechProfile.balanced.manifest)
        #expect(SpeechProfile.balanced.manifest == ParakeetModel.manifest)
    }
}

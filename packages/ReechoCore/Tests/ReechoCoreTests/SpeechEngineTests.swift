// SpeechEngineTests.swift
// The engine stage and the default dictation graph, exercised with a fake
// engine so no model is needed.

import Foundation
import Testing

@testable import ReechoCore

/// Returns a fixed transcript and counts how often it was asked.
final class FakeSpeechEngine: SpeechEngine, @unchecked Sendable {
    let id = "fake"
    let sampleRate: Double
    let maximumDuration: Double?
    private let transcript: String
    private let lock = NSLock()
    private var calls: [Int] = []
    private var prepared = 0

    init(transcript: String, sampleRate: Double = 16_000, maximumDuration: Double? = nil) {
        self.maximumDuration = maximumDuration
        self.transcript = transcript
        self.sampleRate = sampleRate
    }

    /// Sample counts of the transcribe calls so far.
    var transcribedSampleCounts: [Int] { lock.withLock { calls } }
    var prepareCount: Int { lock.withLock { prepared } }

    func prepare() async throws {
        lock.withLock { prepared += 1 }
    }

    func transcribe(_ samples: [Float]) async throws -> String {
        lock.withLock { calls.append(samples.count) }
        return samples.isEmpty ? "" : transcript
    }
}

@Suite struct SpeechEngineTests {
    @Test func stageWritesTheEngineTranscript() async throws {
        let engine = FakeSpeechEngine(transcript: "hello world")
        let payload = PipelinePayload(samples: [0.1, 0.2, 0.3], sampleRate: 16_000, text: "stale")
        let result = try await SpeechEngineStage(engine: engine).process(payload)
        #expect(result.text == "hello world")
        #expect(result.samples == payload.samples)
        #expect(engine.transcribedSampleCounts == [3])
    }

    @Test func emptyPayloadYieldsNoTextWithoutCallingTheEngine() async throws {
        let engine = FakeSpeechEngine(transcript: "thank you for watching")
        let result = try await SpeechEngineStage(engine: engine).process(PipelinePayload(text: "stale"))
        #expect(result.text.isEmpty)
        #expect(engine.transcribedSampleCounts.isEmpty)
    }

    @Test func longRecordingReachesTheEngineInPiecesCutAtPauses() async throws {
        // Four 6 s phrases with 0.5 s pauses: 25.5 s for an engine that takes 10 s at a time.
        let phrase = Signal.speech(duration: 6, sampleRate: 16_000)
        let pause = Signal.silence(duration: 0.5, sampleRate: 16_000)
        let samples = Array([phrase, phrase, phrase, phrase].joined(separator: pause))
        let engine = FakeSpeechEngine(transcript: "words", maximumDuration: 10)
        let result = try await SpeechEngineStage(engine: engine).process(
            PipelinePayload(samples: samples, sampleRate: 16_000))
        let pieces = engine.transcribedSampleCounts
        #expect(pieces.count == 4)
        #expect(pieces.allSatisfy { $0 <= 160_000 })
        #expect(pieces.reduce(0, +) == samples.count)
        #expect(result.text == "words words words words")
    }

    @Test func recordingWithinTheEngineLimitIsTranscribedInOnePass() async throws {
        let samples = Signal.speech(duration: 10, sampleRate: 16_000)
        let engine = FakeSpeechEngine(transcript: "words", maximumDuration: 10)
        let result = try await SpeechEngineStage(engine: engine).process(
            PipelinePayload(samples: samples, sampleRate: 16_000))
        #expect(engine.transcribedSampleCounts == [160_000])
        #expect(result.text == "words")
        #expect(FakeSpeechEngine(transcript: "").maximumDuration == nil)
    }

    @Test func rejectsAudioAtAnotherSampleRate() async {
        let stage = SpeechEngineStage(engine: FakeSpeechEngine(transcript: "x"))
        await #expect(throws: SpeechEngineError.sampleRateMismatch(expected: 16_000, actual: 48_000)) {
            try await stage.process(PipelinePayload(samples: [0.1], sampleRate: 48_000))
        }
    }

    @Test func dictationGraphHasTheDocumentedStages() throws {
        let pipeline = try Pipeline(Pipeline.dictation(engine: FakeSpeechEngine(transcript: "x")))
        #expect(pipeline.slots.map(\.stage.id) == ["resample", "edge-trim", "speech-engine", "rule-formatter"])
    }

    @Test func dictationGraphTranscribesAndFormatsSpeech() async throws {
        let engine = FakeSpeechEngine(transcript: "um send the report to fourteen hundred people")
        let recording =
            Signal.silence(duration: 0.5, sampleRate: 48_000) + Signal.speech(duration: 1, sampleRate: 48_000)
            + Signal.silence(duration: 0.5, sampleRate: 48_000)
        let result = try await Pipeline(Pipeline.dictation(engine: engine))
            .run(PipelinePayload(samples: recording, sampleRate: 48_000))
        #expect(result.payload.text == "Send the report to 1400 people.")
        #expect(result.payload.sampleRate == 16_000)
        #expect(result.reports.map(\.outcome) == [.completed, .completed, .completed, .completed])
        // The engine saw 16 kHz audio with the silent edges removed.
        let heard = try #require(engine.transcribedSampleCounts.first)
        #expect(heard > 14_000 && heard < 32_000)
    }

    @Test func silentRecordingNeverProducesText() async throws {
        let engine = FakeSpeechEngine(transcript: "thank you for watching")
        let pipeline = try Pipeline(Pipeline.dictation(engine: engine))
        let recordings = [
            [],
            Signal.silence(duration: 3, sampleRate: 48_000),
            Signal.noise(amplitude: 0.001, duration: 3, sampleRate: 48_000),
        ]
        for recording in recordings {
            let result = try await pipeline.run(PipelinePayload(samples: recording, sampleRate: 48_000))
            #expect(result.payload.text.isEmpty)
        }
        #expect(engine.transcribedSampleCounts.isEmpty)
    }

    @Test func dictationGraphUsesTheEngineSampleRate() async throws {
        let engine = FakeSpeechEngine(transcript: "ok", sampleRate: 8_000)
        let recording = Signal.speech(duration: 1, sampleRate: 48_000)
        let result = try await Pipeline(Pipeline.dictation(engine: engine))
            .run(PipelinePayload(samples: recording, sampleRate: 48_000))
        #expect(result.payload.sampleRate == 8_000)
        #expect(result.payload.text == "Ok.")
    }

    @Test func fakeEngineCountsPrepare() async throws {
        let engine = FakeSpeechEngine(transcript: "x")
        try await engine.prepare()
        #expect(engine.prepareCount == 1)
        #expect(try await engine.transcribe([]).isEmpty)
    }
}

import Testing

@testable import ReechoCore

/// Stands in for a speech engine that invents text whenever it is given any audio at all,
/// which is how Whisper-family models behave on silence.
private struct HallucinatingEngine: Stage {
    let id = "engine"
    func process(_ payload: PipelinePayload) async throws -> PipelinePayload {
        var payload = payload
        payload.text = payload.containsAudio ? "thank you for watching" : ""
        return payload
    }
}

@Suite struct AudioStagesTests {
    private func pipeline(recording: [Float], sampleRate: Double) throws -> Pipeline {
        let capture = CaptureBuffer(sampleRate: sampleRate)
        capture.append(recording)
        return try Pipeline(
            [StageSlot(CaptureStage { capture.payload() })] + Pipeline.audioPreprocessing()
                + [StageSlot(HallucinatingEngine())])
    }

    @Test func recordingWithSpeechReachesTheEngineTrimmedAt16kHz() async throws {
        let recording =
            Signal.silence(duration: 1, sampleRate: 48_000) + Signal.speech(duration: 1, sampleRate: 48_000)
            + Signal.silence(duration: 3, sampleRate: 48_000) + Signal.speech(duration: 1, sampleRate: 48_000)
            + Signal.silence(duration: 2, sampleRate: 48_000)
        let result = try await pipeline(recording: recording, sampleRate: 48_000).run(PipelinePayload())
        #expect(result.reports.map(\.stageID) == ["capture", "resample", "edge-trim", "engine"])
        #expect(result.payload.sampleRate == 16_000)
        // 5 s from first to last speech (pause included) plus 0.15 s padding on each side.
        #expect(abs(result.payload.duration - 5.3) < 0.06)
        #expect(result.payload.text == "thank you for watching")
    }

    @Test(arguments: [Float(0), 0.003])
    func silentRecordingProducesNoText(noise: Float) async throws {
        let recording = Signal.noise(amplitude: noise, duration: 4, sampleRate: 44_100)
        let result = try await pipeline(recording: recording, sampleRate: 44_100).run(PipelinePayload())
        #expect(!result.payload.containsAudio)
        #expect(result.payload.duration == 0)
        #expect(result.payload.text.isEmpty)
    }

    @Test func emptyRecordingProducesNoText() async throws {
        let result = try await pipeline(recording: [], sampleRate: 48_000).run(PipelinePayload())
        #expect(result.payload.text.isEmpty)
    }

    @Test func captureStageKeepsExistingTextAndPropagatesErrors() async throws {
        struct Unplugged: Error {}
        let stage = CaptureStage { PipelinePayload(samples: [0.1], sampleRate: 8_000) }
        let output = try await stage.process(PipelinePayload(text: "kept"))
        #expect(output == PipelinePayload(samples: [0.1], sampleRate: 8_000, text: "kept"))
        await #expect(throws: Unplugged.self) {
            try await CaptureStage { throw Unplugged() }.process(PipelinePayload())
        }
    }

    @Test func stagesRejectAnInvalidSampleRate() async {
        let payload = PipelinePayload(samples: [0.1], sampleRate: 0)
        await #expect(throws: AudioStageError.invalidSampleRate(0)) { try await ResampleStage().process(payload) }
        await #expect(throws: AudioStageError.invalidSampleRate(0)) { try await EdgeTrimStage().process(payload) }
        #expect(payload.duration == 0)
    }

    @Test func resampleStageHonoursItsTargetRate() async throws {
        let payload = PipelinePayload(samples: Signal.sine(frequency: 200, duration: 0.5, sampleRate: 16_000))
        let output = try await ResampleStage(targetRate: 8_000).process(payload)
        #expect(output.sampleRate == 8_000)
        #expect(output.samples.count == 4_000)
    }

    @Test func summaryDescribesSpeechAndSilence() async throws {
        let recording = PipelinePayload(
            samples: Signal.silence(duration: 1, sampleRate: 48_000)
                + Signal.sine(frequency: 200, amplitude: 0.25, duration: 2, sampleRate: 48_000),
            sampleRate: 48_000)
        let processed = try await Pipeline(Pipeline.audioPreprocessing()).run(recording).payload
        let summary = RecordingSummary(recording: recording, processed: processed)
        #expect(summary.recordedDuration == 3)
        #expect(summary.description == "Heard 2.2 s of speech in a 3.0 s recording (peak -12 dBFS)")

        let silent = PipelinePayload(samples: Signal.silence(duration: 1.5, sampleRate: 16_000))
        let gated = try await Pipeline(Pipeline.audioPreprocessing()).run(silent).payload
        #expect(
            RecordingSummary(recording: silent, processed: gated).description
                == "No speech detected in a 1.5 s recording")
    }
}

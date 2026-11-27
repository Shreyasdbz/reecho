// TranscriptionEvalTests.swift
// The transcription eval with a scripted engine, so the scoring and the
// report are checked without a model.

import ReechoCore
import Testing

@testable import ReechoEvals

/// Answers with the transcript registered for the number of samples it is given.
private struct ScriptedEngine: SpeechEngine {
    let id = "scripted"
    let sampleRate = 16_000.0
    let transcripts: [Int: String]
    func prepare() async throws {}
    func transcribe(_ samples: [Float]) async throws -> String { transcripts[samples.count] ?? "" }
}

private struct EngineOnly: Stage {
    let id = "speech-engine"
    let engine: ScriptedEngine
    func process(_ payload: PipelinePayload) async throws -> PipelinePayload {
        var payload = payload
        payload.text = try await engine.transcribe(payload.samples)
        return payload
    }
}

@Suite struct TranscriptionEvalTests {
    private let cases = [
        TranscriptionCase(
            name: "exact", recording: PipelinePayload(samples: [Float](repeating: 0.1, count: 16_000)),
            reference: "The quick brown fox."),
        TranscriptionCase(
            name: "one wrong", recording: PipelinePayload(samples: [Float](repeating: 0.1, count: 32_000)),
            reference: "send the report today"),
        TranscriptionCase(name: "silence", recording: PipelinePayload(samples: []), reference: ""),
    ]

    private func pipeline(silenceText: String = "") throws -> Pipeline {
        let engine = ScriptedEngine(transcripts: [
            16_000: "the quick brown fox", 32_000: "send a report today", 0: silenceText,
        ])
        return try Pipeline([StageSlot(EngineOnly(engine: engine))])
    }

    @Test func scoresEachRecordingAndTheCorpus() async throws {
        let results = try await TranscriptionEval.run(pipeline: try pipeline(), cases: cases, passes: 3)
        #expect(results.map(\.wordErrorRate) == [0, 0.25, 0])
        #expect(results.map(\.wordErrors) == [0, 1, 0])
        #expect(results.map(\.audioDuration) == [1, 2, 0])
        #expect(results.allSatisfy { $0.passes.count == 3 })
        let report = TranscriptionReport(engineID: "scripted", machine: "test machine", results: results)
        #expect(report.wordErrorRate == 0.125)
        #expect(report.hallucinations == 0)
    }

    @Test func countsTextOnSilenceAsHallucination() async throws {
        let results = try await TranscriptionEval.run(
            pipeline: try pipeline(silenceText: "thank you"), cases: cases, passes: 1)
        let report = TranscriptionReport(engineID: "scripted", machine: "test machine", results: results)
        #expect(report.hallucinations == 1)
        #expect(results[2].wordErrorRate == 1)
        #expect(results[2].warmMilliseconds() == nil)
        #expect(report.markdown.contains("| Recordings without speech that produced text | 1 of 1 |"))
    }

    @Test func separatesFirstPassFromWarmPasses() {
        func pass(_ ms: Int64) -> [StageReport] {
            [
                StageReport(stageID: "resample", outcome: .completed, duration: .milliseconds(1)),
                StageReport(stageID: "speech-engine", outcome: .completed, duration: .milliseconds(ms)),
            ]
        }
        let result = TranscriptionCaseResult(
            name: "a", audioDuration: 2, reference: "one two", hypothesis: "one two",
            passes: [pass(900), pass(40), pass(60), pass(50), pass(70)])
        #expect(result.milliseconds(pass: 0) == 901)
        #expect(result.milliseconds(pass: 0, stageID: "speech-engine") == 900)
        #expect(result.warmMilliseconds(stageID: "speech-engine") == 55)
        let odd = TranscriptionCaseResult(
            name: "b", audioDuration: 2, reference: "", hypothesis: "",
            passes: [pass(900), pass(40), pass(60), pass(50)])
        #expect(odd.warmMilliseconds() == 51)
    }

    @Test func rendersMarkdown() async throws {
        let results = try await TranscriptionEval.run(pipeline: try pipeline(), cases: cases, passes: 2)
        let report = TranscriptionReport(
            engineID: "scripted", machine: "test machine", notes: ["Corpus: three scripted recordings."],
            prepareDuration: .milliseconds(1_500), results: results)
        let markdown = report.markdown
        #expect(markdown.hasPrefix("# Transcription eval: scripted\n"))
        #expect(markdown.contains("Produced by `TranscriptionEval` on test machine."))
        #expect(markdown.contains("Corpus: three scripted recordings."))
        #expect(markdown.contains("| Word error rate, all recordings | 12.5% (1 errors in 8 words) |"))
        #expect(markdown.contains("| Engine prepare (verify, load and warm up the model) | 1500.0 ms |"))
        #expect(markdown.contains("| Recording | speech-engine |"))
        #expect(markdown.contains("  - output: send a report today"))
        #expect(markdown.contains("  - reference: (no speech)"))
        #expect(markdown.contains("  - output: (no text)"))
        let empty = TranscriptionReport(engineID: "scripted", machine: "m", results: [])
        #expect(empty.wordErrorRate == 0)
        #expect(empty.markdown.contains("| Engine prepare (verify, load and warm up the model) | n/a ms |"))
    }
}

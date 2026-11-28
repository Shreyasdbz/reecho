// VocabularyEvalTests.swift
// The vocabulary eval's scoring, and the check that a dictionary stage which
// does nothing is refused.

import Foundation
import ReechoCore
import Testing

@testable import ReechoEvals

/// An engine that writes a fixed text per recording, keyed by the number of samples.
private struct ScriptedEngine: SpeechEngine {
    let id = "scripted"
    let sampleRate: Double = 16_000
    let texts: [Int: String]
    func prepare() async throws {}
    func transcribe(_ samples: [Float]) async throws -> String { texts[samples.count] ?? "" }
}

/// A vocabulary stage that does nothing.
private struct IdleVocabularyStage: Stage {
    let id = VocabularyStage.stageID
    func process(_ payload: PipelinePayload) async throws -> PipelinePayload { payload }
}

private let dictionary = ["Supabase", "Wispr", "Tailscale"]

private func recording(_ length: Int) -> PipelinePayload {
    PipelinePayload(samples: [Float](repeating: 0.1, count: length), sampleRate: 16_000)
}

private let cases = [
    VocabularyCase(
        name: "h1", recording: recording(16_000), reference: "The login is handled by Supabase.",
        dictionary: dictionary),
    VocabularyCase(
        name: "h2", recording: recording(16_001), reference: "Tailscale and Supabase and Tailscale.",
        dictionary: dictionary),
    VocabularyCase(
        name: "d1", recording: recording(16_002), reference: "She spoke in a whisper.", dictionary: dictionary),
]

private let engine = ScriptedEngine(texts: [
    16_000: "the login is handled by Superbase", 16_001: "tail scale and Superbase and tailscale",
    16_002: "she spoke in a whisper",
])

private func stages(_ last: (any Stage)?) -> [StageSlot] {
    [StageSlot(SpeechEngineStage(engine: engine)), StageSlot(RuleFormatterStage(formatter: RuleFormatter()))]
        + (last.map { [StageSlot($0)] } ?? [])
}

@Suite struct VocabularyEvalTests {
    @Test func occurrencesAreWholeWordsWithExactCapitalisation() {
        #expect(VocabularyScore.occurrences(of: "ADR", in: "ADR, an ADR. ADRs and adr; (ADR)") == 3)
        #expect(VocabularyScore.occurrences(of: "Saoirse", in: "Saoirse's laptop") == 1)
        #expect(VocabularyScore.occurrences(of: "WER", in: "ANSWER POWER") == 0)
        #expect(VocabularyScore.occurrences(of: "", in: "anything") == 0)
    }

    @Test func casesKnowTheirTermsAndWhetherTheyAreDistractors() {
        #expect(cases.map(\.terms) == [["Supabase"], ["Supabase", "Tailscale"], []])
        #expect(cases.map(\.isDistractor) == [false, false, true])
    }

    @Test func theDictionaryArmIsScoredAgainstTheBaseline() async throws {
        let store = InMemoryDictionaryStore(dictionary.map { DictionaryEntry(term: $0) })
        let baseline = try await VocabularyEval.run(
            name: "No dictionary", detail: "default graph", pipeline: Pipeline(stages(nil)), cases: cases,
            dictionary: dictionary)
        let with = try await VocabularyEval.run(
            name: "Dictionary", detail: "vocabulary stage", pipeline: Pipeline(stages(VocabularyStage(store: store))),
            cases: cases, dictionary: dictionary, timedStageID: VocabularyStage.stageID)
        #expect(baseline.expected == 4)
        #expect(baseline.recalled == 0)
        #expect(baseline.medianMilliseconds == nil)
        #expect(with.recalled == 4)
        #expect(with.recall == 1)
        #expect(with.flips == 0)
        #expect(with.falseFlipRate == 0)
        #expect(with.wordErrorRate == 0)
        #expect(baseline.wordErrorRate > 0)
        #expect(with.medianMilliseconds != nil)
        let report = VocabularyReport(engineID: "scripted", machine: "test", notes: ["a note"], arms: [baseline, with])
        try report.verifyDictionaryHasEffect()
        let markdown = report.markdown
        #expect(markdown.contains("| No dictionary | 0.0% (0/4) | 0.0% (0/1) | 0 |"))
        #expect(markdown.contains("| Dictionary | 100.0% (4/4) | 0.0% (0/1) | 0 | 0.0% |"))
        #expect(markdown.contains("- a note"))
        #expect(markdown.contains("| h1 | The login is handled by Supabase. | The login is handled by Superbase. |"))
        #expect(!markdown.contains("## False flips"))
    }

    /// The requirement from issue #24: a biasing stage that silently does nothing must fail.
    @Test func aVocabularyStageThatDoesNothingIsRefused() async throws {
        let baseline = try await VocabularyEval.run(
            name: "No dictionary", detail: "", pipeline: Pipeline(stages(nil)), cases: cases, dictionary: dictionary)
        let idle = try await VocabularyEval.run(
            name: "Dictionary", detail: "", pipeline: Pipeline(stages(IdleVocabularyStage())), cases: cases,
            dictionary: dictionary)
        let report = VocabularyReport(engineID: "scripted", machine: "test", arms: [baseline, idle])
        #expect(throws: VocabularyEvalError.dictionaryHasNoEffect(baseline: 0, dictionary: 0)) {
            try report.verifyDictionaryHasEffect()
        }
        #expect(
            VocabularyEvalError.dictionaryHasNoEffect(baseline: 0, dictionary: 0).description.contains("does nothing"))
    }

    @Test func aCorpusThatCannotTellIsRefused() {
        func result(_ reference: String, distractor: Bool) -> VocabularyCaseResult {
            VocabularyCaseResult(
                name: "x", reference: reference, hypothesis: reference, isDistractor: distractor,
                dictionary: dictionary)
        }
        func report(_ results: [VocabularyCaseResult], arms: Int = 2) -> VocabularyReport {
            VocabularyReport(
                engineID: "e", machine: "m",
                arms: (0..<arms).map { VocabularyArm(name: "\($0)", detail: "", results: results) })
        }
        for broken in [
            report([result("Supabase", distractor: false)], arms: 1), report([result("whisper", distractor: true)]),
            report([result("Supabase", distractor: false)]),
        ] {
            #expect(throws: VocabularyEvalError.self) { try broken.verifyDictionaryHasEffect() }
        }
        #expect(VocabularyEvalError.corpusCannotTell("no distractor recording").description.contains("no distractor"))
        let empty = VocabularyArm(name: "empty", detail: "", results: [])
        #expect(empty.recall == 0)
        #expect(empty.falseFlipRate == 0)
        #expect(empty.wordErrorRate == 0)
        #expect(VocabularyReport(engineID: "e", machine: "m", arms: []).markdown.contains("# Vocabulary eval: e"))
    }

    @Test func falseFlipsAreCountedAndListed() {
        let flipped = VocabularyCaseResult(
            name: "d1", reference: "She spoke in a whisper.", hypothesis: "She spoke in a Wispr Wispr.",
            isDistractor: true, dictionary: dictionary)
        let clean = VocabularyCaseResult(
            name: "h1", reference: "Use Supabase.", hypothesis: "Use Supabase.", isDistractor: false,
            dictionary: dictionary)
        #expect(flipped.flips == ["Wispr": 2])
        let baseline = VocabularyArm(name: "No dictionary", detail: "", results: [clean, clean])
        let arm = VocabularyArm(name: "Rescoring", detail: "", results: [clean, flipped], medianMilliseconds: 12.345)
        #expect(arm.flips == 2)
        #expect(arm.falseFlipRate == 1)
        let subset = arm.subset { $0.name == "h1" }
        #expect(subset.flips == 0)
        let markdown = VocabularyReport(
            engineID: "e", machine: "m", arms: [baseline, arm], subsets: [("Held-out voices", [subset])]
        ).markdown
        #expect(markdown.contains("## Held-out voices\n\n| Arm |"))
        #expect(markdown.contains("| Rescoring | 100.0% (1/1) | 0.0% (0/0) | 0 | 0.0% | n/a |"))
        #expect(markdown.contains("## False flips: Rescoring"))
        #expect(markdown.contains("- `d1` said “She spoke in a whisper.”, written “She spoke in a Wispr Wispr.”"))
        #expect(markdown.contains("| 12.35 ms |"))
    }

    @Test func median() {
        #expect(VocabularyEval.median([]) == nil)
        #expect(VocabularyEval.median([3, 1, 2]) == 2)
        #expect(VocabularyEval.median([4, 1, 2, 3]) == 2.5)
    }
}

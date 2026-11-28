// Tier0Tests.swift
// The comparison against the Tier 0 targets and the baseline report, from
// hand-built runs, so every verdict is checked without audio or a model.

import Foundation
import Testing

@testable import ReechoEvals

private func result(
    _ id: String, reference: String, hypothesis: String, seconds: Double = 10, warm: [Double] = [100, 120],
    tags: [String] = ["clean-read"]
) -> CorpusRecordingResult {
    CorpusRecordingResult(
        id: id, tags: tags, audioSeconds: seconds, reference: reference, hypothesis: hypothesis,
        firstPassMilliseconds: 150, warmMilliseconds: warm, stageMilliseconds: ["speech-engine": 90, "trim": 1])
}

private func run(
    engine: String = "reecho", hypothesis: String = "one two three four", silence: String = "",
    warm: [Double] = [100, 120], seconds: Double = 10, stages: [String] = ["trim", "speech-engine"]
) -> CorpusRun {
    CorpusRun(
        engine: engine, corpusVersion: "1.0.0", stages: stages,
        results: [
            result("speech", reference: "one two three four", hypothesis: hypothesis, seconds: seconds, warm: warm),
            result("silence", reference: "", hypothesis: silence, tags: ["no-speech"]),
        ])
}

private func verdicts(_ checks: [TargetCheck]) -> [TargetVerdict] { checks.map(\.verdict) }

@Suite struct Tier0TargetsTests {
    private let quiet = IdleSample(process: "Reecho.app", seconds: 30, cpuPercent: 0.2, footprintMegabytes: 300)
    private let bare = IdleSample(
        process: "Reecho.app, no model", seconds: 30, cpuPercent: 0, footprintMegabytes: 21, engineLoaded: false)

    @Test func nothingBeyondTheSuiteIsCalledMet() {
        let checks = Tier0Targets.checks(run: run(), comparisons: [], idle: [])
        #expect(checks.count == 7)
        #expect(
            verdicts(checks) == [
                .notMeasured, .notMeasured, .notMeasured, .notMeasured, .notMeasured, .notMeasured, .met,
            ])
        #expect(checks[0].measured.contains("the insertion leg is not in this number"))
    }

    @Test func toolIdleSamplesDoNotSatisfyAppTargets() {
        let tool = IdleSample(
            process: "reecho-eval, release build, Parakeet loaded after one transcription",
            seconds: 60, cpuPercent: 0.1, footprintMegabytes: 20)
        let checks = Tier0Targets.checks(run: run(), comparisons: [], idle: [tool])
        #expect(checks[3...5].map(\.verdict) == [.notMeasured, .notMeasured, .notMeasured])
    }

    @Test func meetsWhatItCanMeasure() {
        let worse = run(engine: "other", hypothesis: "one two three")
        let checks = Tier0Targets.checks(
            run: run(), comparisons: [worse, run(engine: "far", hypothesis: "")], idle: [quiet, bare])
        #expect(verdicts(checks) == [.notMeasured, .met, .notMeasured, .met, .met, .met, .met])
        #expect(checks[1].measured == "0.0% against 25.0% for other")
        #expect(checks[3].measured == "0.2% of one core over 30 s (Reecho.app)")
        #expect(checks[4].measured == "21 MB footprint (Reecho.app, no model)")
        #expect(checks[5].measured == "300 MB footprint (Reecho.app)")
    }

    @Test func failsEachTargetItMisses() {
        let heavy = IdleSample(process: "Reecho.app", seconds: 30, cpuPercent: 1.5, footprintMegabytes: 531)
        let bloated = IdleSample(
            process: "Reecho.app, no model", seconds: 30, cpuPercent: 0, footprintMegabytes: 41, engineLoaded: false)
        let checks = Tier0Targets.checks(
            run: run(hypothesis: "one two", silence: "Thank you.", warm: [300, 900]),
            comparisons: [run(engine: "other")],
            idle: [heavy, bloated])
        #expect(verdicts(checks) == [.notMet, .notMet, .notMeasured, .notMet, .notMet, .notMet, .notMet])
        #expect(checks[6].measured == "1 of 1 recordings without speech produced text")
    }

    @Test func latencyNeedsATenSecondRecordingAndSilenceNeedsARecording() {
        let short = CorpusRun(
            engine: "reecho", corpusVersion: "1",
            results: [result("speech", reference: "one", hypothesis: "one", seconds: 3)])
        let checks = Tier0Targets.checks(run: short, comparisons: [], idle: [])
        #expect(checks[0].measured == "no recording of 8 to 12 s was run")
        #expect(checks[6].verdict == .notMeasured)
    }
}

@Suite struct BaselineReportTests {
    private let manifest = CorpusManifest(
        version: "1.0.0",
        sources: [
            .init(
                id: "s", name: "Source", homepage: "https://e.org", licence: "CC0", licenceURL: "https://e.org/l",
                attribution: "A")
        ],
        files: [.init(id: "f", source: "s", format: "wav", bytes: 1, sha256: "0")], recordings: [])

    @Test func rendersEverySection() {
        let report = BaselineReport(
            machine: "Test Mac", command: "scripts/run-evals.sh", notes: ["A note."], manifest: manifest, run: run(),
            comparisons: [run(engine: "other", hypothesis: "one two three", silence: "you", stages: [])],
            coldMilliseconds: [900, 1_100], prepareMilliseconds: [500],
            idle: [IdleSample(process: "Reecho.app", seconds: 30, cpuPercent: 0.25, footprintMegabytes: 310.04)])
        let text = report.markdown
        #expect(text.hasPrefix("# Tier 0 baseline: reecho\n"))
        #expect(text.contains("Produced by the eval suite on Test Mac."))
        #expect(text.contains("Reproduce with `scripts/run-evals.sh`."))
        #expect(text.contains("A note."))
        #expect(text.contains("Version 1.0.0: 2 recordings, 0.3 minutes of audio, 4 reference words."))
        #expect(text.contains("| Idle CPU | under 1% | 0.25% of one core over 30 s (Reecho.app) | met |"))
        #expect(text.contains("| Tag | reecho | other |"))
        #expect(text.contains("| all speech | 0.0% (0 / 4, 1) | 25.0% (1 / 4, 1) |"))
        #expect(text.contains("| clean-read | 0.0% (0 / 4, 1) | 25.0% (1 / 4, 1) |"))
        #expect(text.contains("- **reecho**: text on 0 of 1."))
        #expect(text.contains("- **other**: text on 1 of 1.\n  - silence: you"))
        #expect(text.contains("| reecho | warm, 8 to 12 s recordings | 110.0 | 119.0 | 120.0 | 2 |"))
        #expect(text.contains("| reecho | cold | 1000.0 | 1090.0 | 1100.0 | 2 |"))
        #expect(text.contains("| reecho | engine prepare | 500.0 | 500.0 | 500.0 | 1 |"))
        #expect(text.contains("| trim | speech-engine |\n| --- | --- |\n| 1.0 ms | 90.0 ms |"))
        #expect(text.contains("| Reecho.app | 30.0 | 0.25 | 310.0 |"))
        #expect(text.contains("| [Source](https://e.org) | [CC0](https://e.org/l) | 1 |"))
    }

    @Test func saysWhatWasNotMeasured() {
        let text = BaselineReport(machine: "m", command: "c", manifest: manifest, run: run(stages: [])).markdown
        #expect(text.contains("## Idle\n\nNot measured."))
        #expect(text.contains("| reecho | cold | n/a | n/a | n/a | 0 |"))
        #expect(!text.contains("## Per stage"))
    }

    @Test func idleSampleWithoutTheFieldIsReadAsEngineLoaded() throws {
        let old = Data(#"{"process":"app","seconds":30,"cpuPercent":0.1,"footprintMegabytes":500}"#.utf8)
        #expect(try JSONDecoder().decode(IdleSample.self, from: old).engineLoaded)
        let bare = IdleSample(
            process: "Reecho.app", seconds: 1, cpuPercent: 0, footprintMegabytes: 20, engineLoaded: false)
        #expect(try JSONDecoder().decode(IdleSample.self, from: JSONEncoder().encode(bare)) == bare)
    }
}

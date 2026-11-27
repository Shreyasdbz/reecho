import Foundation
import ReechoCore
import Testing

@testable import ReechoEvals

@Suite struct EdgeTrimEvalTests {
    private static let reportURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Reports/edge-trim.md")

    @Test func committedReportMatchesTheCurrentTrimmer() throws {
        let report = EdgeTrimEval.run(cases: EdgeTrimEval.syntheticCorpus())
        if ProcessInfo.processInfo.environment["REECHO_WRITE_REPORTS"] != nil {
            try report.markdown.write(to: Self.reportURL, atomically: true, encoding: .utf8)
        }
        let committed = try String(contentsOf: Self.reportURL, encoding: .utf8)
        #expect(committed == report.markdown, "Edge trim results changed; regenerate the report and review the diff.")
    }

    @Test func defaultTrimmerGatesSilenceAndLosesNoSpeechThatStandsOutFromTheNoise() {
        let report = EdgeTrimEval.run(cases: EdgeTrimEval.syntheticCorpus())
        #expect(report.falseAccepts == 0)
        let audible = report.results(withSignalToNoiseAtLeast: 10)
        #expect(audible.count >= 29)
        #expect(audible.filter { !$0.passed }.map(\.name) == [])
    }

    @Test func scoringReportsEachKindOfFailure() {
        let rate = 1_000.0
        let burst = SyntheticAudio.voiced(peakDecibels: -6, duration: 1, sampleRate: rate)
        let quiet = SyntheticAudio.silence(duration: 1, sampleRate: rate)
        let cases = [
            EdgeTrimCase(name: "speech", samples: quiet + burst + quiet, sampleRate: rate, speech: [1_000..<2_000]),
            EdgeTrimCase(name: "mislabelled silence", samples: quiet + burst, sampleRate: rate, speech: []),
            EdgeTrimCase(name: "inaudible speech", samples: quiet, sampleRate: rate, speech: [0..<500]),
        ]
        let deaf = EdgeTrimmer(absoluteFloor: 0, thresholdCeiling: 0)
        let report = EdgeTrimEval.run(cases: cases)
        #expect(report.results.map(\.passed) == [true, false, false])
        #expect(report.falseAccepts == 1)
        #expect(report.falseRejects == 1)
        #expect(report.results[0].silenceRemoved > 0.8)
        #expect(report.markdown.contains("| mislabelled silence | no | n/a | yes | 100.0% |"))
        #expect(report.markdown.contains("FAIL"))
        #expect(EdgeTrimEval.run(trimmer: deaf, cases: cases).falseRejects == 2)

        // A trimmer with a threshold between the two bursts clips the quieter one.
        let soft = SyntheticAudio.voiced(peakDecibels: -40, duration: 1, sampleRate: rate)
        let uneven = EdgeTrimCase(
            name: "uneven", samples: burst + soft, sampleRate: rate, speech: [0..<1_000, 1_000..<2_000])
        let strict = EdgeTrimmer(padding: 0, absoluteFloor: -30, thresholdCeiling: -30)
        let clipped = EdgeTrimEval.run(trimmer: strict, cases: [uneven])
        #expect(clipped.clipped == 1)
        #expect(clipped.results[0].speechKept < 1)
    }

    @Test func syntheticSignalsHaveTheRequestedLevels() {
        #expect(abs(SyntheticAudio.amplitude(decibels: -20) - 0.1) < 1e-6)
        let noise = SyntheticAudio.noise(rmsDecibels: -40, count: 16_000)
        #expect(abs(AudioLevel(samples: noise).rmsDecibels - (-40)) < 0.5)
        let voiced = SyntheticAudio.voiced(peakDecibels: -12, duration: 1, sampleRate: 16_000)
        #expect(AudioLevel(samples: voiced).peakDecibels < -12)
        #expect(AudioLevel(samples: voiced).peakDecibels > -16)
    }
}

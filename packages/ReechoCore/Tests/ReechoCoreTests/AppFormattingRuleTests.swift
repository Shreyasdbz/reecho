// Tests field matching, unchanged defaults, and the formatter used by a dictation.

import Testing

@testable import ReechoCore

@Suite struct AppFormattingRuleTests {
    private let bundle = "example.editor"
    private var rules: [AppFormattingRule] {
        [
            AppFormattingRule(bundleIdentifier: bundle, appName: "Editor", style: .noAddedPeriod),
            AppFormattingRule(bundleIdentifier: bundle, appName: "Editor", field: .multiline, style: .numbersAsSpoken),
        ]
    }

    @Test func exactFieldWinsAndUnknownFieldUsesOnlyTheAppRule() {
        #expect(AppFormattingRule.style(for: bundle, field: .multiline, rules: rules) == .numbersAsSpoken)
        #expect(AppFormattingRule.style(for: bundle, field: .singleLine, rules: rules) == .noAddedPeriod)
        #expect(AppFormattingRule.style(for: bundle, field: nil, rules: rules) == .noAddedPeriod)
        #expect(AppFormattingRule.style(for: "different.app", field: .multiline, rules: rules) == .standard)
        #expect(AppFormattingRule.style(for: bundle, field: nil, rules: Array(rules.suffix(1))) == .standard)
    }

    @Test(arguments: [
        (AppFormattingRule.Style.standard, "I have 25 apples."),
        (.noAddedPeriod, "I have 25 apples"),
        (.numbersAsSpoken, "I have twenty five apples."),
    ]) func examplesUseTheSelectedFormatter(style: AppFormattingRule.Style, expected: String) {
        #expect(style.exampleOutput == expected)
    }

    @Test func selectedFormatterChangesOnlyItsRuleInTheGraph() async throws {
        let engine = FakeSpeechEngine(transcript: "meet at five p.m")
        let recording = PipelinePayload(samples: Signal.speech(duration: 0.5, sampleRate: 16_000))
        let regular = ProfileTranscriber(engine: { engine })
        let numbers = ProfileTranscriber(
            engine: { engine }, formatter: { AppFormattingRule.Style.numbersAsSpoken.formatter })
        #expect(try await regular.transcribe(recording) == RuleFormatter().format("meet at five p.m"))
        #expect(try await numbers.transcribe(recording) == "Meet at five p.m.")
        #expect(AppFormattingRule.Style.noAddedPeriod.formatter.format("hello there") == "Hello there")
        #expect(AppFormattingRule.Style.noAddedPeriod.formatter.format("hello there!") == "Hello there!")
    }
}

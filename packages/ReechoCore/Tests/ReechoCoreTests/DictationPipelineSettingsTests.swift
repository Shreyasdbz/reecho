// Verifies user controls affect the real dictation graph and its timing reports.

import Foundation
import Testing

@testable import ReechoCore

@Suite struct DictationPipelineSettingsTests {
    @Test @MainActor func dictationReportsSkippedStagesWithoutChangingTheDefaultGraph() async throws {
        let engine = FakeSpeechEngine(transcript: "hello world")
        let store = InMemoryDictionaryStore()
        let recording = PipelinePayload(samples: Signal.speech(duration: 0.5, sampleRate: 16_000))
        let settings = DictationPipelineSettings(
            disabledStageIDs: ["edge-trim", "rule-formatter", "vocabulary", "speech-engine", "resample", "unknown"])
        var reports: [StageReport] = []
        let configured = ProfileTranscriber(
            engine: { engine }, vocabulary: store, settings: { settings }, onReports: { reports = $0 })
        let standard = ProfileTranscriber(engine: { engine }, vocabulary: store)

        #expect(try await configured.transcribe(recording) == "hello world")
        #expect(
            reports.map(\.stageID)
                == DictationPipelineStep.allCases.filter { $0 != .snippets && $0 != .cleanup }.map(\.id))
        #expect(reports.map(\.outcome) == [.completed, .skipped, .completed, .skipped, .skipped])
        #expect(reports.filter { $0.outcome == .skipped }.allSatisfy { $0.duration == .zero })
        #expect(try await standard.transcribe(recording) == "Hello world.")
    }

    @Test @MainActor func snippetExpansionCanBeSkippedWithoutDisablingTheAppFormatter() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = SpokenSnippetStore(url: folder.appendingPathComponent("snippets.json"))
        try store.save([SpokenSnippet(name: "signature", text: "  hello there\n")])
        let engine = FakeSpeechEngine(transcript: "insert snippet signature")
        let recording = PipelinePayload(samples: Signal.speech(duration: 0.5, sampleRate: 16_000))
        let formatter: @MainActor @Sendable () -> RuleFormatter = {
            AppFormattingRule.Style.noAddedPeriod.formatter
        }
        let enabled = ProfileTranscriber(engine: { engine }, snippets: store, formatter: formatter)
        var reports: [StageReport] = []
        let disabled = ProfileTranscriber(
            engine: { engine }, snippets: store, formatter: formatter,
            settings: { DictationPipelineSettings(disabledStageIDs: [DictationPipelineStep.snippets.id]) },
            onReports: { reports = $0 })

        #expect(try await enabled.transcribe(recording) == "  hello there\n")
        #expect(try await disabled.transcribe(recording) == "Insert snippet signature")
        #expect(reports.first { $0.stageID == DictationPipelineStep.snippets.id }?.outcome == .skipped)
    }

    @Test @MainActor func disablingFormatTextBypassesEvenAnAppRule() async throws {
        let engine = FakeSpeechEngine(transcript: AppFormattingRule.Style.exampleInput)
        let recording = PipelinePayload(samples: Signal.speech(duration: 0.5, sampleRate: 16_000), language: "en")
        let style = AppFormattingRule.Style.noAddedPeriod
        let enabled = ProfileTranscriber(engine: { engine }, formatter: { style.formatter })
        var reports: [StageReport] = []
        let disabled = ProfileTranscriber(
            engine: { engine }, formatter: { style.formatter },
            settings: { DictationPipelineSettings(disabledStageIDs: [DictationPipelineStep.formatting.id]) },
            onReports: { reports = $0 })

        #expect(try await enabled.transcribe(recording) == style.exampleOutput)
        #expect(try await disabled.transcribe(recording) == AppFormattingRule.Style.exampleInput)
        #expect(reports.first { $0.stageID == DictationPipelineStep.formatting.id }?.outcome == .skipped)
    }

    @Test @MainActor func contextualNumbersFollowAppAndPipelineOptions() async throws {
        let text = "it opened in twenty twenty and call five five five one two three four"
        let engine = FakeSpeechEngine(transcript: text)
        let recording = PipelinePayload(samples: Signal.speech(duration: 0.5, sampleRate: 16_000))
        let standard = ProfileTranscriber(engine: { engine })
        let spoken = ProfileTranscriber(
            engine: { engine }, formatter: { AppFormattingRule.Style.numbersAsSpoken.formatter })
        let disabled = ProfileTranscriber(
            engine: { engine }, settings: { .init(disabledStageIDs: [DictationPipelineStep.formatting.id]) })

        #expect(try await standard.transcribe(recording) == "It opened in 2020 and call 555-1234.")
        #expect(
            try await spoken.transcribe(recording)
                == "It opened in twenty twenty and call five five five one two three four.")
        #expect(try await disabled.transcribe(recording) == text)
    }

    @Test @MainActor func disablingApplyDictionaryAlsoDisablesItsNumberProtection() async throws {
        let engine = FakeSpeechEngine(transcript: "start project twenty")
        let store = InMemoryDictionaryStore([DictionaryEntry(term: "Project Twenty", replacement: "Project XX")])
        let recording = PipelinePayload(samples: Signal.speech(duration: 0.5, sampleRate: 16_000))
        let enabled = ProfileTranscriber(engine: { engine }, vocabulary: store)
        let disabled = ProfileTranscriber(
            engine: { engine }, vocabulary: store,
            settings: { .init(disabledStageIDs: [DictationPipelineStep.dictionary.id]) })

        #expect(try await enabled.transcribe(recording) == "Start Project XX.")
        #expect(try await disabled.transcribe(recording) == "Start project 20.")
    }

    @Test @MainActor func spokenNumbersDoNotChangeVerbatimSnippetText() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = SpokenSnippetStore(url: folder.appendingPathComponent("snippets.json"))
        let source = "  call five five five one two three four\nin twenty twenty  "
        try store.save([SpokenSnippet(name: "contact", text: source)])
        let engine = FakeSpeechEngine(transcript: "insert snippet contact")
        let transcriber = ProfileTranscriber(engine: { engine }, snippets: store)
        let recording = PipelinePayload(samples: Signal.speech(duration: 0.5, sampleRate: 16_000))
        let output = try await transcriber.transcribe(recording)
        #expect(Array(output.utf8) == Array(source.utf8))
    }
}

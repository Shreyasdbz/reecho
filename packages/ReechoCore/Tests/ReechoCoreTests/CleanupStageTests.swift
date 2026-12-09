import Foundation
import Testing

@testable import ReechoCore

#if canImport(NaturalLanguage)
    @Suite struct CleanupStageTests {
        private static let original = "Please send Sa\u{0301}oirse the the reminder for $19.95 tomorrow."

        private struct Provider: CleanupProvider {
            let review: @Sendable () async throws -> Bool
            func approves(original: String, candidate: String) async throws -> Bool {
                try await review()
            }
        }

        private enum Unavailable: Error { case model }

        private static let unexpected = Provider {
            Issue.record("Ineligible text reached the model")
            return true
        }

        @Test func preservesOriginalNameNumberAndPunctuationBytes() async throws {
            let input = PipelinePayload(text: Self.original, language: "en-GB")
            let result = try await CleanupStage(provider: Provider { true }).process(input)
            #expect(
                result.text.utf8.elementsEqual("Please send Sa\u{0301}oirse the reminder for $19.95 tomorrow.".utf8))
        }

        @Test(arguments: [
            "",
            "Say the the word",
            String(repeating: "Please send the the reminder. ", count: 20),
            "Please send the the the checked reminder tomorrow.",
            "Please send the the checked reminder to the the office tomorrow.",
            "The the first reminder is ready. Please send the the next one tomorrow.",
            "Please send the the checked reminder. The THE next one can wait.",
            "Please send the the THE checked reminder tomorrow.",
            "Please send the the checked reminder\nwith the other file.",
            "Please write “send the the reminder” in his notes tomorrow.",
            "Please see The The in the music lineup for tomorrow.",
            "Please send the checked reminder for tomorrow morning.",
        ])
        func unsuitableTextDoesNotReachTheModel(_ text: String) async throws {
            let input = PipelinePayload(text: text, language: "en")
            #expect(try await CleanupStage(provider: Self.unexpected).process(input) == input)
        }

        @Test func straightSingleQuotesProtectQuotedText() async throws {
            let input = PipelinePayload(
                text: "Please write 'send the the reminder' in his notes tomorrow.", language: "en")
            #expect(try await CleanupStage(provider: Self.unexpected).process(input) == input)
        }

        @Test func straightApostropheInAContractionDoesNotBlockCleanup() async throws {
            let input = PipelinePayload(text: "I can't send the the reminder before tomorrow morning.", language: "en")
            let result = try await CleanupStage(provider: Provider { true }).process(input)
            #expect(result.text == "I can't send the reminder before tomorrow morning.")
        }

        @Test func skipsVerbatimSnippetsAndOtherLanguages() async throws {
            let stage = CleanupStage(provider: Self.unexpected)
            var input = PipelinePayload(text: Self.original, language: "en")
            input.hasVerbatimText = true
            #expect(try await stage.process(input) == input)
            input.hasVerbatimText = false
            input.language = "fr"
            #expect(try await stage.process(input) == input)
            input.language = nil
            #expect(try await stage.process(input) == input)
        }

        @Test(arguments: [
            DictionaryEntry(term: "the the"),
            DictionaryEntry(term: "other term", aliases: ["the the"]),
            DictionaryEntry(term: "other term", replacement: "the the"),
            DictionaryEntry(term: "the reminder"),
        ])
        func leavesDictionaryMatchesAlone(_ entry: DictionaryEntry) async throws {
            let stage = CleanupStage(provider: Self.unexpected, dictionary: InMemoryDictionaryStore([entry]))
            let input = PipelinePayload(text: Self.original, language: "en")
            #expect(try await stage.process(input) == input)
        }

        @Test(arguments: ["the the checked reminder.", "the checked reminder."])
        func protectsPunctuatedDictionaryReplacementsInOriginalAndCandidate(_ replacement: String) async throws {
            let entry = DictionaryEntry(term: "other term", replacement: replacement)
            let stage = CleanupStage(provider: Self.unexpected, dictionary: InMemoryDictionaryStore([entry]))
            let input = PipelinePayload(text: "Please send me the the checked reminder.", language: "en")
            #expect(try await stage.process(input) == input)
        }

        @Test func guardDeclineAndInferenceFailureLeaveExactInput() async throws {
            let input = PipelinePayload(text: Self.original, language: "en")
            let declined = try await CleanupStage(provider: Provider { false }).process(input)
            #expect(declined.text.utf8.elementsEqual(input.text.utf8))
            let stage = CleanupStage(provider: Provider { throw Unavailable.model })
            let result = try await Pipeline([StageSlot(stage, isOptional: true)]).run(input)
            #expect(result.payload.text.utf8.elementsEqual(input.text.utf8))
            #expect(result.reports[0].outcome == .fellBack(reason: "inference"))
        }

        @Test func timeoutDoesNotWaitForAnUncooperativeProvider() async throws {
            let (release, continuation) = AsyncStream.makeStream(of: Void.self)
            defer { continuation.finish() }
            let stage = CleanupStage(
                provider: Provider {
                    // Detached work doesn't inherit cancellation; the provider waits even after the deadline.
                    await Task.detached { for await _ in release {} }.value
                    return true
                }, timeout: .milliseconds(10))
            let input = PipelinePayload(text: Self.original, language: "en")
            let result = try await Pipeline([StageSlot(stage, isOptional: true)]).run(input)
            #expect(result.payload.text.utf8.elementsEqual(input.text.utf8))
            #expect(result.reports[0].outcome == .fellBack(reason: "deadline"))
        }

        @Test func cancellingDoesNotDeliverText() async throws {
            let (started, continuation) = AsyncStream.makeStream(of: Void.self)
            let stage = CleanupStage(
                provider: Provider {
                    continuation.finish()
                    try await Task.sleep(for: .seconds(5))
                    return true
                }, timeout: .seconds(5))
            let task = Task { try await stage.process(PipelinePayload(text: Self.original, language: "en")) }
            for await _ in started {}
            task.cancel()
            await #expect(throws: CancellationError.self) { try await task.value }
        }

        @Test func disablingFormatTextAlsoSkipsCleanupInTheDictationGraph() async throws {
            let engine = FakeSpeechEngine(transcript: Self.original)
            let input = PipelinePayload(samples: Signal.speech(duration: 0.5, sampleRate: 16_000), language: "en")
            for settings in [
                DictationPipelineSettings(),
                DictationPipelineSettings(disabledStageIDs: ["rule-formatter"], cleanupEnabled: true),
            ] {
                let slots = Pipeline.dictation(engine: engine, cleanupProvider: Self.unexpected, settings: settings)
                let result = try await Pipeline(slots).run(input)
                #expect(result.reports.first { $0.stageID == DictationPipelineStep.cleanup.id }?.outcome == .skipped)
            }
            let slots = Pipeline.dictation(
                engine: engine, formatter: AppFormattingRule.Style.noAddedPeriod.formatter,
                vocabulary: InMemoryDictionaryStore(), cleanupProvider: Provider { true },
                settings: DictationPipelineSettings(cleanupEnabled: true))
            let result = try await Pipeline(slots).run(input)
            #expect(result.reports.suffix(3).map(\.stageID) == ["rule-formatter", "local-cleanup", "vocabulary"])
            #expect(!result.payload.text.contains(" the the "))
        }
    }
#endif

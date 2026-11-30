// Exercises summary provider selection, chunk boundaries and grounded output.
#if os(macOS)
    import Foundation
    import Testing

    @testable import ReechoCore

    struct StubSummaryProvider: SummaryProvider {
        let id: String
        let availability: SummaryAvailability
        var choose: @Sendable ([SummaryExcerpt], Bool) async throws -> SummarySelection

        func select(from excerpts: [SummaryExcerpt], meeting: Bool) async throws -> SummarySelection {
            try await choose(excerpts, meeting)
        }
    }

    @Suite struct StudioSummaryTests {
        @Test func mapAndReduceStayBoundedAndKeepCanonicalText() async throws {
            let passages = (0..<39).map {
                MemoPassage(start: Double($0), end: Double($0 + 1), text: "Point \($0)")
            }
            let source = try SummarySource(
                transcript: passages.map(\.text).joined(separator: " "), passages: passages,
                memo: VoiceMemo(duration: 39))
            let requests = Requests()
            let provider = StubSummaryProvider(id: "mock", availability: .available) { excerpts, _ in
                await requests.append(excerpts.count)
                return SummarySelection(overview: Array(excerpts.map(\.id).prefix(1)), keyPoints: [])
            }
            let result = try await SummaryGenerator(providers: [provider]).generate(from: source)
            #expect(await requests.counts == [16, 16, 7, 2, 2])
            #expect(result.overview.map(\.text) == ["Point 0"])
            #expect(result.overview.first?.start == 0)
            #expect(result.providerID == "mock")
        }

        @Test func dropsUnknownIDsDuplicatesAndInvalidPlaybackAddresses() async throws {
            let passages = [
                MemoPassage(start: 0, end: 1, text: "   "),
                MemoPassage(start: 1, end: 2, text: "Bring a map."),
                MemoPassage(start: 2, end: 3, text: "Bring a map."),
                MemoPassage(start: 50, end: 51, text: "Use the side door."),
                MemoPassage(start: -.infinity, end: 4, text: "Take notes."),
            ]
            let source = try SummarySource(
                transcript: passages.map(\.text).joined(separator: " "), passages: passages,
                memo: VoiceMemo(duration: 10, meetingTitle: "Review"))
            let provider = StubSummaryProvider(id: "mock", availability: .available) { _, _ in
                SummarySelection(overview: [-1, 2, 3], keyPoints: [3, 99, 2], actions: [1, 4], decisions: [999])
            }
            let result = try await SummaryGenerator(providers: [provider]).generate(from: source)
            #expect(result.actions.map(\.id) == [1, 4])
            #expect(result.actions.map(\.start) == [1, nil])
            #expect(result.overview.map(\.text) == ["Use the side door."])
            #expect(result.overview.first?.start == nil)
            #expect(result.keyPoints.isEmpty)
            #expect(result.decisions.isEmpty)
        }

        @Test func paragraphContainsAtMostThreeDistinctCanonicalExcerptsInTranscriptOrder() async throws {
            let passages = ["Bring a map.", "Bring a map.", "Use the south door.", "Take notes.", "Call tomorrow."]
                .enumerated().map { MemoPassage(start: Double($0), end: Double($0 + 1), text: $1) }
            let source = try SummarySource(
                transcript: passages.map(\.text).joined(separator: " "), passages: passages, memo: VoiceMemo())
            let provider = StubSummaryProvider(id: "mock", availability: .available) { _, _ in
                SummarySelection(paragraph: [99, 4, 2, 1, 3, 5])
            }
            let generated = try await SummaryGenerator(providers: [provider]).generate(from: source)
            let persisted = try JSONEncoder().encode(generated.sidecar)
            let decoded = try JSONDecoder().decode(StudioSummary.Sidecar.self, from: persisted)
            #expect(
                StudioSummary(sidecar: decoded, source: source)?.paragraph
                    == "Bring a map. Use the south door. Take notes.")
        }

        @Test func paragraphMarksOmissionsAndCutOffSentences() async throws {
            let fragment = String(repeating: "After discussion ", count: 10) + "we did not"
            let source = try SummarySource(
                transcript: "\(fragment) approve the budget and The vendor was approved.",
                passages: nil, memo: VoiceMemo())
            #expect(source.excerpts.map(\.text) == [fragment, "approve the budget and The vendor was approved."])

            let final = MemoPassage(start: 1, end: 2, text: "The vendor was approved.")
            let first = MemoPassage(start: 0, end: 1, text: "\(fragment) approve the budget.")
            let timedSource = try SummarySource(
                transcript: "\(first.text) \(final.text)", passages: [first, final], memo: VoiceMemo())
            #expect(timedSource.excerpts.map(\.text) == [fragment, "approve the budget.", final.text])
            for (ids, expected) in [
                ([1, 3], "\(fragment) … The vendor was approved."),
                ([1], "\(fragment) …"),
                ([2], "… approve the budget."),
                ([1, 2, 3], "\(first.text) \(final.text)"),
            ] {
                let provider = StubSummaryProvider(id: "mock", availability: .available) { _, _ in
                    SummarySelection(paragraph: ids)
                }
                let result = try await SummaryGenerator(providers: [provider]).generate(from: timedSource)
                #expect(result.paragraph == expected)
            }
        }

        @Test func unavailableProvidersNeverReceiveTextAndInstalledFallbackWins() async throws {
            let source = try SummarySource(transcript: "A note.", passages: nil, memo: VoiceMemo())
            for reason in [
                SummaryAvailability.deviceNotEligible, .appleIntelligenceNotEnabled, .modelNotReady, .unavailable,
            ] {
                let first = StubSummaryProvider(id: "apple", availability: reason) { _, _ in
                    Issue.record("Unavailable provider must not be called")
                    throw SummaryError.unavailable
                }
                let generator = SummaryGenerator(providers: [first])
                #expect(generator.availability == reason)
                await #expect(throws: SummaryError.unavailable) { try await generator.generate(from: source) }
                let second = StubSummaryProvider(id: "fallback", availability: .available) { excerpts, _ in
                    SummarySelection(overview: excerpts.map(\.id), keyPoints: [], actions: [1])
                }
                let withFallback = SummaryGenerator(providers: [first, second])
                #expect(withFallback.availability == .available)
                let result = try await withFallback.generate(from: source)
                #expect(result.providerID == "fallback")
                #expect(result.actions.isEmpty)
            }
        }

        @Test func longUnbrokenTextKeepsUnicodeAndDisagreeingTimingsAreIgnored() throws {
            let text = String(repeating: "地", count: 550)
            let source = try SummarySource(
                transcript: text, passages: [.init(start: 1, end: 2, text: "Different words")], memo: VoiceMemo())
            #expect(source.excerpts.allSatisfy { $0.text.utf8.count <= 180 && $0.start == nil })
            #expect(source.excerpts.map(\.text).joined() == text)
        }

        @Test func anEmptyOrEntirelyInvalidSelectionDoesNotProduceASummary() async throws {
            let provider = StubSummaryProvider(id: "mock", availability: .available) { _, _ in
                SummarySelection(overview: [99], keyPoints: [])
            }
            let generator = SummaryGenerator(providers: [provider])
            for text in ["", "Some words"] {
                let source = try SummarySource(transcript: text, passages: nil, memo: VoiceMemo())
                await #expect(throws: SummaryError.noExcerpts) { try await generator.generate(from: source) }
            }
        }

        private actor Requests {
            var counts: [Int] = []
            func append(_ count: Int) { counts.append(count) }
        }
    }
#endif

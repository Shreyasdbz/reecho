// Exercises local provider selection, chunking, and rejection of ungrounded summaries.
#if os(macOS)
    import Foundation
    import Testing

    @testable import ReechoCore

    let summaryFixtureText =
        "Okay before everyone heads out please put the maps on the table by the door. Elena said she will bring them Monday."
    let summaryFixtureOutput = "The group discussed where to leave the maps. Elena will deliver them on Monday."

    struct StubSummaryProvider: SummaryProvider {
        let id: String
        let availability: SummaryAvailability
        var choose: @Sendable (SummaryRequest) async throws -> String

        func summarize(_ request: SummaryRequest) async throws -> String { try await choose(request) }
    }

    @Suite struct StudioSummaryTests {
        @Test func mapAndReduceStayBounded() async throws {
            let source = SummarySource(
                transcript: String(repeating: summaryFixtureText + " ", count: 48),
                memo: VoiceMemo(meetingTitle: "Map review"))
            let requests = Requests()
            let provider = StubSummaryProvider(id: "mock", availability: .available) { request in
                await requests.append(request)
                return summaryFixtureOutput
            }
            let result = try await SummaryGenerator(providers: [provider]).generate(from: source)
            let calls = await requests.calls
            #expect(calls.map(\.reducing) == [false, false, false, true, true])
            #expect(calls.allSatisfy { $0.meeting && $0.text.utf8.count <= 2400 })
            #expect(result.paragraph == summaryFixtureOutput)
            #expect(result.providerID == "mock")
        }

        @Test func shortClosingDecisionReachesMapAndReduce() async throws {
            let filler = String(repeating: summaryFixtureText + " ", count: 20)
            let padding = String(repeating: "okay ", count: (2400 - filler.utf8.count) / 5)
            let source = SummarySource(
                transcript: filler + padding + "Decision: release approved.", memo: VoiceMemo(meetingTitle: "Review"))
            let decision = "The group discussed the maps. The release was approved."
            let requests = Requests()
            let provider = StubSummaryProvider(id: "mock", availability: .available) { request in
                await requests.append(request)
                return request.text.contains("release") ? decision : summaryFixtureOutput
            }
            let result = try await SummaryGenerator(providers: [provider]).generate(from: source)
            let mapCalls = await requests.calls.filter { !$0.reducing }
            #expect(mapCalls.count == 2)
            #expect(mapCalls.allSatisfy { $0.text.utf8.count <= 2400 })
            #expect(mapCalls.last?.text.hasSuffix("Decision: release approved.") == true)
            #expect(result.paragraph == decision)
        }

        @Test(arguments: [
            "The group discussed where to leave the maps. Morgan will deliver them on Monday.",
            "The group discussed where to leave the maps. Elena will deliver 50 on Monday.",
            "The group discussed where to leave the maps. Elena will deliver them on Friday.",
            "The group discussed where to leave the maps. Elena will deliver them to Berlin.",
            summaryFixtureText,
            "We discussed where to leave the maps. Elena will deliver them on Monday.",
            "Maps were discussed.",
        ])
        func rejectsUnsupportedOrExtractiveOutputThenRetries(_ bad: String) async throws {
            let source = SummarySource(transcript: summaryFixtureText, memo: VoiceMemo())
            let requests = Requests()
            let provider = StubSummaryProvider(id: "mock", availability: .available) { request in
                await requests.append(request)
                return request.retrying ? summaryFixtureOutput : bad
            }
            let generated = try await SummaryGenerator(providers: [provider]).generate(from: source)
            #expect(await requests.calls.map(\.retrying) == [false, true])
            #expect(generated.paragraph == summaryFixtureOutput)
        }

        @Test(arguments: [
            ("-5", "5", "−5"),
            ("5", "−5", "+5"),
            ("minus 5", "+5", "-5"),
            ("+5", "minus 5", "5"),
            ("12 minus -5", "5", "-5"),
            ("(after recalibration) −5", "5", "-5"),
            ("(after recalibration) 5", "(after recalibration) −5", "+5"),
        ])
        func reversedNumericSignsTriggerRetry(_ original: String, _ reversed: String, _ equivalent: String) async throws
        {
            let source = SummarySource(
                transcript: "The gauge showed \(original) during the final check so the team talked about the reading.",
                memo: VoiceMemo())
            let requests = Requests()
            let provider = StubSummaryProvider(id: "mock", availability: .available) { request in
                await requests.append(request)
                return "The reading was \(request.retrying ? equivalent : reversed). The group discussed the result."
            }
            let result = try await SummaryGenerator(providers: [provider]).generate(from: source)
            #expect(await requests.calls.map(\.retrying) == [false, true])
            #expect(result.paragraph == "The reading was \(equivalent). The group discussed the result.")
        }

        @Test(arguments: ["12 minus 5", "12 - 5", "12-5", "(12) − 5", "(2 + (12 )) − 5"])
        func subtractionKeepsBothOperandsPositive(_ expression: String) async throws {
            let source = SummarySource(
                transcript: "The team used \(expression) when working out the total during their final review.",
                memo: VoiceMemo())
            let requests = Requests()
            let accurate = "The group discussed the calculation. They subtracted 5 from 12."
            let provider = StubSummaryProvider(id: "mock", availability: .available) { request in
                await requests.append(request)
                return request.retrying ? accurate : "The group discussed the calculation. They subtracted −5 from 12."
            }
            let result = try await SummaryGenerator(providers: [provider]).generate(from: source)
            #expect(await requests.calls.map(\.retrying) == [false, true])
            #expect(result.paragraph == accurate)
        }

        @Test func hyphenatedDateCannotBeReassembledFromGroundedNumbers() async throws {
            let source = SummarySource(
                transcript:
                    "The team compared the 2026-04-08 deadline with 2026-05-12 during the final calendar review.",
                memo: VoiceMemo())
            let provider = StubSummaryProvider(id: "mock", availability: .available) { _ in
                "The group discussed the schedule. The deadline was 2026-04-12."
            }
            await #expect(throws: SummaryError.ungrounded) {
                try await SummaryGenerator(providers: [provider]).generate(from: source)
            }
        }

        @Test(arguments: [
            ("3-5 and 7–9", "3-9", "7-9"),
            ("3–5 and 7-9", "3–9", "3-5"),
            ("3 to 5 and 7 through 9", "3–9", "3–5"),
            ("3–5 and 7–9", "between 3 and 9", "between 7 and 9"),
            ("4-08-26 and 5-12-26", "4-12-26", "5–12–26"),
            ("4/08/26 and 5/12/26", "4/12/26", "5/12/26"),
        ])
        func numericCompoundsMustMatchWhole(_ original: String, _ invented: String, _ known: String) async throws {
            let source = SummarySource(
                transcript:
                    "During the final review, the team compared \(original) and recorded both values for later.",
                memo: VoiceMemo())
            let requests = Requests()
            let provider = StubSummaryProvider(id: "mock", availability: .available) { request in
                await requests.append(request)
                return "The group reviewed the entries. The recorded value was \(request.retrying ? known : invented)."
            }
            let result = try await SummaryGenerator(providers: [provider]).generate(from: source)
            #expect(await requests.calls.map(\.retrying) == [false, true])
            #expect(result.paragraph == "The group reviewed the entries. The recorded value was \(known).")
        }

        @Test(arguments: [
            ("3 to 5", "3–5"),
            ("3 through 5", "3–5"),
            ("from 3 to 5", "3–5"),
            ("between 3 and 5", "3–5"),
            ("10:15–11:45", "10:15"),
            ("10:15–11:45", "11:45"),
            ("10:15 through 11:45", "10:15–11:45"),
        ])
        func groundedRangesCanBeReformattedOrSummarizedByEndpoint(_ original: String, _ reported: String) async throws {
            let source = SummarySource(
                transcript: "During the final review, the team recorded \(original) and documented it for later.",
                memo: VoiceMemo())
            let accurate = "The group reviewed the entries. The recorded value was \(reported)."
            let requests = Requests()
            let provider = StubSummaryProvider(id: "mock", availability: .available) { request in
                await requests.append(request)
                return accurate
            }
            let result = try await SummaryGenerator(providers: [provider]).generate(from: source)
            #expect(await requests.calls.map(\.retrying) == [false])
            #expect(result.paragraph == accurate)
        }

        @Test func repeatedInvalidOutputIsNotSaved() async throws {
            let source = SummarySource(transcript: summaryFixtureText, memo: VoiceMemo())
            let provider = StubSummaryProvider(id: "mock", availability: .available) { _ in
                "The group discussed the maps. Someone committed to delivering 400 copies."
            }
            await #expect(throws: SummaryError.ungrounded) {
                try await SummaryGenerator(providers: [provider]).generate(from: source)
            }
        }

        @Test func unavailableProvidersNeverReceiveTextAndInstalledFallbackWins() async throws {
            let source = SummarySource(transcript: summaryFixtureText, memo: VoiceMemo())
            for reason in [
                SummaryAvailability.deviceNotEligible, .appleIntelligenceNotEnabled, .modelNotReady, .unavailable,
            ] {
                let first = StubSummaryProvider(id: "apple", availability: reason) { _ in
                    Issue.record("Unavailable provider must not be called")
                    throw SummaryError.unavailable
                }
                let generator = SummaryGenerator(providers: [first])
                #expect(generator.availability == reason)
                await #expect(throws: SummaryError.unavailable) { try await generator.generate(from: source) }
                let second = StubSummaryProvider(id: "fallback", availability: .available) { _ in summaryFixtureOutput }
                let withFallback = SummaryGenerator(providers: [first, second])
                #expect(withFallback.availability == .available)
                #expect(try await withFallback.generate(from: source).providerID == "fallback")
            }
        }

        @Test func shortOrRepetitiveSpeechNeverRunsTheModel() async throws {
            let provider = StubSummaryProvider(id: "mock", availability: .available) { _ in
                Issue.record("Insufficient input must not reach inference")
                return summaryFixtureOutput
            }
            let generator = SummaryGenerator(providers: [provider])
            for text in ["", "Hi, this is a test.", String(repeating: "Okay then. ", count: 12)] {
                let source = SummarySource(transcript: text, memo: VoiceMemo())
                await #expect(throws: SummaryError.insufficientContent) { try await generator.generate(from: source) }
            }
        }

        private actor Requests {
            var calls: [SummaryRequest] = []
            func append(_ request: SummaryRequest) { calls.append(request) }
        }
    }
#endif

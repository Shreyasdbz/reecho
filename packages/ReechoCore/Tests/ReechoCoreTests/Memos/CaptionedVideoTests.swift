// Verifies caption layer windows and why video export can be unavailable.

#if os(macOS)
    import AVFoundation
    import Testing

    @testable import ReechoCore

    @Suite struct CaptionedVideoTests {
        @Test func layerWindowsKeepGapsAndClipAtVideoEnd() throws {
            let cues = try CaptionedVideo.layerCues(
                [
                    MemoPassage(start: 0, end: 0.5, text: "Ready."),
                    MemoPassage(start: 1.125, end: 3.4, text: "Café & tea."),
                    MemoPassage(start: 4, end: 5, text: "Beyond the video."),
                ],
                speakerTurns: [MeetingTurn(speaker: 1, start: 1, end: 4).named("Dr. Lee")], videoEnd: 2_750)
            #expect(cues.map(\.start) == [0, 1_125])
            #expect(cues.map(\.end) == [500, 2_750])
            #expect(cues.map(\.beginTime) == [AVCoreAnimationBeginTimeAtZero, AVCoreAnimationBeginTimeAtZero + 1.125])
            #expect(cues.map(\.duration) == [0.5, 1.625])
            #expect(cues.last?.lines == ["Dr. Lee: Café & tea."])
        }

        @Test func longCorrectedLabelKeepsEveryLayerWithinTwoLines() throws {
            let name = String(repeating: "A", count: 95)
            let cues = try CaptionedVideo.layerCues(
                [MemoPassage(start: 0, end: 4, text: "Please open the blue notebook.")],
                speakerTurns: [MeetingTurn(speaker: 1, start: 0, end: 4).named(name)], videoEnd: 4_000)
            #expect(cues.count == 2)
            #expect(cues.map(\.start) == [0, 2_000])
            #expect(cues.map(\.end) == [2_000, 4_000])
            #expect(cues.allSatisfy { $0.lines.count <= 2 && $0.lines.allSatisfy { $0.count <= 42 } })
            #expect(cues.flatMap(\.lines).joined().hasPrefix("\(name):"))
            #expect(cues.last?.lines.joined(separator: " ").hasSuffix("blue notebook.") == true)
        }

        @Test func distinguishesUnavailableStates() {
            func state(
                screen: Bool = true, draft: Bool = false, video: Bool = true, _ passages: [MemoPassage] = []
            ) -> CaptionedVideo.Unavailable? {
                CaptionedVideo.unavailable(isScreenRecording: screen, isDraft: draft, hasVideo: video) { passages }
            }
            #expect(state(screen: false) == .audioOnly)
            #expect(state(draft: true) == .draft)
            #expect(state(video: false) == .missingVideo)
            #expect(state() == .noTimings)
            #expect(state([MemoPassage(start: 0, end: 1, text: "  ")]) == .noTimings)
            #expect(state([MemoPassage(start: 2, end: 1, text: "Hello.")]) == .invalidTimings)
            #expect(state([MemoPassage(start: 0, end: 1, text: "Hello.")]) == nil)
        }
    }
#endif

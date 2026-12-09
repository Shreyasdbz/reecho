// Verifies subtitle bytes, timing and wrapping for Studio passage fixtures.

#if os(macOS)
    import Testing

    @testable import ReechoCore

    @Suite struct CaptionExportTests {
        @Test func exportGuidanceDistinguishesMissingTranscriptFromMissingTimings() {
            let text = "The blue notebook is ready."
            #expect(CaptionExport.unavailable(transcript: nil, passages: []) == .noTranscript)
            #expect(CaptionExport.unavailable(transcript: " \n", passages: []) == .noSpeech)
            #expect(CaptionExport.unavailable(transcript: text, passages: []) == .needsTimings)
            #expect(
                CaptionExport.unavailable(
                    transcript: text, passages: [MemoPassage(start: 2, end: 1, text: text)]) == .invalidTimings)
            #expect(
                CaptionExport.unavailable(
                    transcript: text, passages: [MemoPassage(start: 0, end: 1, text: text)]) == nil)
        }

        @Test func rendersBothFormatsWithUnicodeAndLiteralMarkup() throws {
            let passages = [
                MemoPassage(start: 1.125, end: 3.25, text: "Café & <茶> 👩🏽‍💻 --> this"),
                MemoPassage(start: 4, end: 6, text: "“Next cue!”"),
            ]
            let srt = try CaptionExport.render(passages, as: .srt)
            let vtt = try CaptionExport.render(passages, as: .vtt)

            #expect(
                srt == "1\n00:00:01,125 --> 00:00:03,250\nCafé & <茶> 👩🏽‍💻 --> this\n\n"
                    + "2\n00:00:04,000 --> 00:00:06,000\n“Next cue!”\n")
            #expect(
                vtt == "WEBVTT\n\n00:00:01.125 --> 00:00:03.250\nCafé &amp; &lt;茶&gt; 👩🏽‍💻 --&gt; this\n\n"
                    + "00:00:04.000 --> 00:00:06.000\n“Next cue!”\n")
        }

        @Test func keepsSRTTextPlainWithoutIntroducingACueBreak() throws {
            let passages = [MemoPassage(start: 0, end: 2, text: "Tea & coffee\r\n\r\n<menu>\0")]
            let srt = try CaptionExport.render(passages, as: .srt)

            #expect(srt == "1\n00:00:00,000 --> 00:00:02,000\nTea & coffee <menu>\u{FFFD}\n")
        }

        @Test func wrapsLongTextOnGraphemesAndStartsANewCueAfterASentence() throws {
            let family = "👩🏽‍💻"
            let first = String(repeating: family, count: 44) + "."
            let passage = MemoPassage(start: 0, end: 5, text: first + "\n\nThis is the next sentence.")
            let output = try CaptionExport.render([passage], as: .vtt)
            let cues = output.split(separator: "\n\n").dropFirst().map {
                $0.split(separator: "\n").dropFirst().map(String.init)
            }

            #expect(cues.first?.count == 2)
            #expect(cues.first?.first == String(repeating: family, count: 42))
            #expect(cues.first?.last == "\(family)\(family).")
            #expect(cues.last?.first == "This is the next sentence.")
            #expect(cues.flatMap { $0 }.allSatisfy { $0.count <= 42 })
        }

        @Test func onlyDialogueCreatesSentenceBoundariesInLabeledCaptions() throws {
            let passage = MemoPassage(start: 0, end: 4, text: "Please start. The review is ready.")
            let speaker = MeetingTurn(speaker: 1, start: 0, end: 4).named("Dr. Lee")
            let srt = try CaptionExport.render([passage], as: .srt, speakerTurns: [speaker])
            let cues = srt.split(separator: "\n\n").map {
                $0.split(separator: "\n").dropFirst(2).joined(separator: " ")
            }
            #expect(cues == ["Dr. Lee: Please start.", "The review is ready."])
        }

        @Test func longSpeakerNameDoesNotChangeDialogueTimingAfterADurationCap() throws {
            let passage = MemoPassage(start: 0, end: 12, text: "International. No.")
            let speaker = MeetingTurn(speaker: 1, start: 0, end: 12)
            let longName = String(repeating: "Lee", count: 33)
            let vtt = try CaptionExport.render([passage], as: .vtt, speakerTurns: [speaker.named(longName)])
            let plain = try CaptionExport.render([passage], as: .vtt)
            func cues(_ output: String) -> [[Substring]] {
                output.split(separator: "\n\n").dropFirst().map { $0.split(separator: "\n") }
            }
            let labeledCues = cues(vtt)
            #expect(labeledCues.compactMap(\.first) == cues(plain).compactMap(\.first))
            #expect(
                labeledCues.compactMap(\.first) == [
                    "00:00:00.000 --> 00:00:06.000", "00:00:09.882 --> 00:00:12.000",
                ])
            let firstLines = try #require(labeledCues.first).dropFirst()
            #expect(firstLines.allSatisfy { $0.count <= 42 })
            #expect(firstLines.joined().hasPrefix("\(longName):"))
            #expect(labeledCues.last?.dropFirst().joined() == "No.")
        }

        @Test func capsDurationAndOrdersOverlappingPassagesWithoutOverlappingCues() throws {
            let passages = [
                MemoPassage(start: 21, end: 23, text: "Overlap."),
                MemoPassage(start: 1, end: 14, text: "Short."),
                MemoPassage(start: 20, end: 22, text: "Before."),
                MemoPassage(start: 24, end: 26, text: "    "),
            ]
            let srt = try CaptionExport.render(passages, as: .srt)
            #expect(
                srt == "1\n00:00:01,000 --> 00:00:07,000\nShort.\n\n"
                    + "2\n00:00:20,000 --> 00:00:22,000\nBefore.\n\n"
                    + "3\n00:00:22,000 --> 00:00:23,000\nOverlap.\n")
        }

        @Test func splitsAnExtendedPassageOverItsExistingTimeline() throws {
            let passage = MemoPassage(start: 10, end: 22, text: "One two three four five six")
            let output = try CaptionExport.render([passage], as: .vtt)
            #expect(
                output == "WEBVTT\n\n00:00:10.000 --> 00:00:16.000\nOne two three\n\n"
                    + "00:00:16.000 --> 00:00:22.000\nfour five six\n")
        }

        @Test func splitsUnspacedCJKAtSentencePunctuationWithClosingQuotes() throws {
            let passage = MemoPassage(start: 0, end: 18, text: "今日も出発。「大丈夫？」「出発だ！」")
            let output = try CaptionExport.render([passage], as: .vtt)
            #expect(
                output == "WEBVTT\n\n00:00:00.000 --> 00:00:06.000\n今日も出発。\n\n"
                    + "00:00:06.000 --> 00:00:12.000\n「大丈夫？」\n\n"
                    + "00:00:12.000 --> 00:00:18.000\n「出発だ！」\n")
        }

        @Test func rejectsAbsentAndUnusableTimings() {
            #expect(throws: CaptionExport.ExportError.noTimedPassages) { try CaptionExport.render([], as: .srt) }
            #expect(throws: CaptionExport.ExportError.invalidTiming) {
                try CaptionExport.render([MemoPassage(start: .nan, end: 2, text: "Invalid")], as: .vtt)
            }
            #expect(throws: CaptionExport.ExportError.invalidTiming) {
                try CaptionExport.render([MemoPassage(start: 2, end: 2, text: "Zero duration")], as: .srt)
            }
        }
    }
#endif

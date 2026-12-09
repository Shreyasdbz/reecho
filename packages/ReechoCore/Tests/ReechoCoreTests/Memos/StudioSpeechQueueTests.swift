// Checks read-aloud text selection, passage indices and playback transitions.
import ReechoCore
import Testing

struct StudioSpeechQueueTests {
    @Test func queuesNonemptyPassagesInOrderWithOptionalSpeakerNames() {
        var queue = StudioSpeechQueue()
        queue.start(
            text: "First note\nThird", passages: [" First\t note ", " ", "Third"], speakers: ["Avery", "Nobody", nil])
        #expect(queue.state == .reading)
        #expect(queue.current?.text == "Avery: First note")
        #expect(queue.current?.passage == 0)
        queue.advance()
        #expect(queue.current?.text == "Third")
        #expect(queue.current?.passage == 2)
        queue.advance()
        #expect(queue.state == .idle)
        #expect(queue.current == nil)
        queue.start(text: "First", passages: ["First"])
        #expect(queue.current?.text == "First")
    }

    @Test(arguments: [
        ["The meeting starts.", "Bring the red folder."], ["The meeting starts."],
        [
            "The meeting starts.", "Bring the blue folder.", "Extra words.",
        ],
    ])
    func regeneratedTimingsNeverReplaceOrTruncateTheSavedTranscript(passages: [String]) {
        var queue = StudioSpeechQueue()
        let saved = "The meeting starts.\nBring the blue folder."
        queue.start(text: saved, passages: passages, speakers: ["Avery", "Jordan"])
        #expect(queue.current?.text == saved)
        #expect(queue.current?.passage == nil)
        queue.advance()
        #expect(queue.state == .idle)
    }

    @Test func readsUntimedTextAndIgnoresEmptyText() {
        var queue = StudioSpeechQueue()
        queue.pause()
        queue.resume()
        queue.advance()
        queue.start(text: " \n ", passages: [" "])
        #expect(queue.state == .idle)
        queue.start(text: " A saved summary. ", passages: [" "])
        #expect(queue.current?.text == "A saved summary.")
        #expect(queue.current?.passage == nil)
    }

    @Test func pauseResumeStopAndReplace() {
        var queue = StudioSpeechQueue()
        queue.start(text: "First Second", passages: ["First", "Second"])
        queue.pause()
        #expect(queue.state == .paused)
        #expect(queue.current?.text == "First")
        queue.advance()
        #expect(queue.state == .paused)
        queue.resume()
        #expect(queue.state == .reading)
        #expect(queue.current?.text == "Second")
        queue.start(text: "New recording")
        #expect(queue.current?.text == "New recording")
        queue.stop()
        #expect(queue.state == .idle)
        #expect(queue.current == nil)
    }
}

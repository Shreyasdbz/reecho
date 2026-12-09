import Testing

@testable import ReechoCore

@MainActor
private final class FakeCapture: DictationAudioCapture {
    struct Unavailable: Error {}

    var calls: [String] = []
    var failsToBegin = false
    var hasAudio = true

    func beginCapture() throws {
        calls.append("begin")
        if failsToBegin { throw Unavailable() }
    }

    func endCapture() -> Bool {
        calls.append("end")
        return hasAudio
    }

    func discardCapture() {
        calls.append("discard")
    }
}

@MainActor
@Suite struct DictationControllerTests {
    @Test func recordingDrivesCaptureAndWaitsForThePipeline() {
        let capture = FakeCapture()
        let controller = DictationController(capture: capture)
        var transitions: [DictationTransition] = []
        controller.onTransition = { transitions.append($0) }

        #expect(controller.handle(.startRequested))
        #expect(controller.state == .recording)
        #expect(controller.handle(.stopRequested))
        #expect(controller.state == .processing)
        #expect(capture.calls == ["begin", "end"])
        #expect(transitions == controller.session.history)

        controller.handle(.transcriptReady)
        controller.handle(.insertionFinished)
        #expect(controller.state == .idle)
    }

    @Test func captureStartCallbackRunsOnlyAfterAudioCaptureBegins() async {
        let capture = FakeCapture()
        let controller = DictationController(capture: capture)
        var order: [String] = []
        controller.onTransition = { transition in
            if transition.to == .recording && controller.capturesAudio { order.append("cue") }
        }
        controller.onCaptureStarted = {
            #expect(capture.calls.last == "begin")
            order.append("snapshot")
        }

        await controller.dictate(transcript: "Scripted text")
        #expect(order.isEmpty)

        controller.handle(.reset)
        controller.handle(.startRequested)
        #expect(order == ["cue", "snapshot"])
        controller.handle(.cancelRequested)

        capture.failsToBegin = true
        controller.handle(.startRequested)
        #expect(order == ["cue", "snapshot", "cue"])
    }

    @Test func emptyCaptureReturnsToIdle() {
        let capture = FakeCapture()
        capture.hasAudio = false
        let controller = DictationController(capture: capture)
        controller.handle(.startRequested)
        controller.handle(.stopRequested)
        #expect(controller.state == .idle)
        #expect(controller.session.history.map(\.event) == [.startRequested, .stopRequested, .cancelRequested])
    }

    @Test func cancelDiscardsTheCapture() {
        let capture = FakeCapture()
        let controller = DictationController(capture: capture)
        controller.handle(.startRequested)
        controller.handle(.cancelRequested)
        #expect(controller.state == .idle)
        #expect(capture.calls == ["begin", "discard"])
    }

    @Test func captureFailureFailsTheSessionAndCanBeReset() {
        let capture = FakeCapture()
        capture.failsToBegin = true
        let controller = DictationController(capture: capture)
        controller.handle(.startRequested)
        #expect(controller.state == .failed(reason: "Unavailable()"))
        #expect(capture.calls == ["begin", "discard"])
        controller.handle(.reset)
        #expect(controller.state == .idle)
    }

    @Test func invalidEventsDoNothing() {
        let capture = FakeCapture()
        let controller = DictationController(capture: capture)
        var transitions = 0
        controller.onTransition = { _ in transitions += 1 }
        #expect(!controller.handle(.stopRequested))
        #expect(!controller.handle(.cancelRequested))
        #expect(capture.calls.isEmpty)
        #expect(transitions == 0)
    }

    @Test func placeholderCaptureAlwaysEndsAtIdle() {
        let controller = DictationController()
        controller.handle(.startRequested)
        #expect(controller.state == .recording)
        controller.handle(.stopRequested)
        #expect(controller.state == .idle)
        controller.handle(.startRequested)
        controller.handle(.cancelRequested)
        #expect(controller.state == .idle)
    }
}

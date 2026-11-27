import Testing

@testable import ReechoCore

@Suite struct DictationSessionTests {
    @Test func happyPathReturnsToIdle() {
        var session = DictationSession()
        for event in [DictationEvent.startRequested, .stopRequested, .transcriptReady, .insertionFinished] {
            let result1 = session.handle(event)
            #expect(result1)
        }
        #expect(session.state == .idle)
        #expect(session.history.map(\.to) == [.recording, .processing, .inserting, .idle])
    }

    @Test(arguments: [DictationState.recording, .processing])
    func cancelReturnsToIdle(from state: DictationState) {
        #expect(DictationSession.nextState(from: state, on: .cancelRequested) == .idle)
    }

    @Test(arguments: [DictationState.recording, .processing, .inserting])
    func failureIsRecordedAndResettable(from state: DictationState) {
        let failed = DictationSession.nextState(from: state, on: .failure(reason: "x"))
        #expect(failed == .failed(reason: "x"))
        #expect(DictationSession.nextState(from: .failed(reason: "x"), on: .reset) == .idle)
    }

    @Test func invalidEventsLeaveStateUnchanged() {
        var session = DictationSession()
        let result2 = session.handle(.stopRequested)
        #expect(!result2)
        let result3 = session.handle(.failure(reason: "x"))
        #expect(!result3)
        #expect(session.state == .idle)
        #expect(session.history.isEmpty)

        session.handle(.startRequested)
        let result4 = session.handle(.startRequested)
        #expect(!result4)
        let result5 = session.handle(.transcriptReady)
        #expect(!result5)
        #expect(session.state == .recording)

        #expect(DictationSession.nextState(from: .inserting, on: .cancelRequested) == nil)
    }
}

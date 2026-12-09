// Checks target feedback placement, conservative fallback and terminal session states.

import Foundation
import ReechoCore
import Testing

struct TargetProcessingFeedbackTests {
    private let screen = CGRect(x: -800, y: 0, width: 800, height: 600)
    private let window = CGRect(x: -770, y: 40, width: 750, height: 520)
    private let field = CGRect(x: -740, y: 200, width: 700, height: 80)

    @Test func prefersTheCaretAndMirrorsNearTheDisplayEdge() {
        #expect(feedback(caret: CGRect(x: -700, y: 220, width: 0, height: 16)) == .target(CGPoint(x: -694, y: 217)))
        #expect(feedback(caret: CGRect(x: -43, y: 220, width: 1, height: 16)) == .target(CGPoint(x: -97, y: 217)))
    }

    @Test func placesBesideTheFieldWhenCaretBoundsAreMissingOrUnreliable() {
        #expect(feedback() == .target(CGPoint(x: -740, y: 172)))
        #expect(feedback(caret: CGRect(x: -710, y: 420, width: 0, height: 16)) == feedback())
        let edgeField = CGRect(x: -740, y: 43, width: 200, height: 20)
        #expect(
            TargetProcessingFeedback.resolve(
                state: .processing, indicatorVisible: true, safe: true, caret: nil, field: edgeField,
                window: window, visibleFrames: [CGRect(x: -800, y: 40, width: 800, height: 560)])
                == .target(CGPoint(x: -740, y: 69)))
    }

    @Test func secureUnknownAndUnreliableTargetsLeaveThePillInPlace() {
        #expect(feedback(safe: false) == .pill)
        for rect in [nil, .zero, .infinite, CGRect(x: 100, y: 100, width: 60, height: 20), window] {
            #expect(
                TargetProcessingFeedback.resolve(
                    state: .processing, indicatorVisible: true, safe: true, caret: nil, field: rect,
                    window: window, visibleFrames: rect == window ? [window] : [screen]) == .pill)
        }
        #expect(
            TargetProcessingFeedback.resolve(
                state: .processing, indicatorVisible: true, safe: true, caret: nil, field: field,
                window: nil, visibleFrames: [screen]) == .pill)
    }

    @Test func hidesOnSuccessFailureCancelAndWhenThePillIsSuppressed() {
        var session = DictationSession()
        session.handle(.startRequested)
        session.handle(.stopRequested)
        #expect(feedback(state: session.state) != .hidden)
        #expect(feedback(state: session.state, visible: false) == .hidden)
        var cancelled = session
        cancelled.handle(.cancelRequested)
        #expect(feedback(state: cancelled.state) == .hidden)
        var failed = session
        failed.handle(.failure(reason: "Test failure"))
        #expect(feedback(state: failed.state) == .hidden)
        session.handle(.transcriptReady)
        #expect(feedback(state: session.state) != .hidden)
        session.handle(.insertionFinished)
        #expect(feedback(state: session.state) == .hidden)
    }

    private func feedback(
        state: DictationState = .processing, visible: Bool = true, safe: Bool = true, caret: CGRect? = nil
    ) -> TargetProcessingFeedback {
        TargetProcessingFeedback.resolve(
            state: state, indicatorVisible: visible, safe: safe, caret: caret, field: field,
            window: window, visibleFrames: [screen])
    }
}

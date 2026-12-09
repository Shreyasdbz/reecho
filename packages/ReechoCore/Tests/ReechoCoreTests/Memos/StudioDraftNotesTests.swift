// Exercises the boundary between local model output and editable draft notes.
import Testing

@testable import ReechoCore

#if os(macOS)
    @Suite struct StudioDraftNotesTests {
        @Test func onlyCanonicalSentencesCanReachTheDraft() {
            let request = DraftNotesRequest(
                transcript: "The blue design was approved. Mira will send the mockup by Friday.")
            let draft = request.validated("N1 A2 A2 A78 A-1 A+2 A01 Omar by Monday")
            #expect(draft.notes == ["The blue design was approved."])
            #expect(draft.actionItems == ["Mira will send the mockup by Friday."])
        }

        @Test func generatedOwnerAndDeadlineDoNotAttachToAnUnassignedAction() {
            let request = DraftNotesRequest(transcript: "The next step is to repeat the test.")
            let draft = request.validated("A1 owner=Mira due=Friday")
            #expect(draft.actionItems == ["The next step is to repeat the test."])
            #expect(request.validated("A1/Mira/Friday").actionItems.isEmpty)
        }
    }
#endif

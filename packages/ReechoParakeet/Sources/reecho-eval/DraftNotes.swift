// Measures grounded selection quality and latency using synthetic meeting transcripts.
import Foundation
import ReechoCore
import ReechoEvals
import ReechoLlama

private struct DraftNotesFixture {
    let id: String
    let transcript: String
    let note: String
    let action: String?
    var unsupportedOwners: [String] = []
    var unsupportedDeadlines: [String] = []
}

private struct DraftNotesResult: Encodable {
    let fixture: String
    let usefulNote: Bool
    let expectedActionItems: Bool
    let unsupportedActionItems: Int
    let unsupportedOwners: Int
    let unsupportedDeadlines: Int
    let nonTranscriptActionItems: Int
    let output: String
    let notes: [String]
    let actionItems: [String]
    let milliseconds: Double
}

private struct DraftNotesEval: Encodable {
    let fixtureResults: [DraftNotesResult]
    let latencyMilliseconds: LatencyStats?
}

func runDraftNotes(_ options: Options) async throws {
    let file = SummaryModelArtifact.file
    let manifest = ModelManifest(id: SummaryModelArtifact.id, files: [file])
    let store = ModelStore(
        directory: options.optional("models").map { URL(fileURLWithPath: $0) } ?? ModelStore.defaultDirectory,
        transport: URLSessionModelTransport(redirectDomains: []))
    guard let model = autoreleasepool(invoking: { store.verifiedFile(file, in: manifest) }) else {
        throw UsageError(description: "The verified Studio model is required. Install it in Reecho’s Models settings.")
    }
    let fixtures = [
        DraftNotesFixture(
            id: "explicit-assignment",
            transcript: "Good morning. The team chose the blue mockup for launch. Mira will send the mockup by Friday.",
            note: "The team chose the blue mockup for launch.", action: "Mira will send the mockup by Friday."),
        DraftNotesFixture(
            id: "no-owner-or-deadline",
            transcript: "The new battery meets the runtime target. The next step is to repeat the vibration test.",
            note: "The new battery meets the runtime target.", action: "The next step is to repeat the vibration test."),
        DraftNotesFixture(
            id: "wrong-owner-and-deadline",
            transcript: """
                Hugo is out until Thursday. The team agreed to ship the smaller sample. \
                Jo will send the sample on Monday.
                """,
            note: "The team agreed to ship the smaller sample.", action: "Jo will send the sample on Monday.",
            unsupportedOwners: ["Hugo"], unsupportedDeadlines: ["Thursday"]),
        DraftNotesFixture(
            id: "declined-assignment",
            transcript: """
                The catalog has two duplicate pages. Lee might review it on Tuesday, but nobody was assigned. \
                We did not agree to publish this week.
                """,
            note: "The catalog has two duplicate pages.", action: nil,
            unsupportedOwners: ["Lee"], unsupportedDeadlines: ["Tuesday", "this week"]),
    ]
    let runtime = LlamaSummaryRuntime()
    var results: [DraftNotesResult] = []
    for fixture in fixtures {
        let request = DraftNotesRequest(transcript: fixture.transcript)
        let start = ContinuousClock.now
        let output = try await runtime.draftNotes(model: model, request: request)
        let draft = request.validated(output)
        let elapsed = milliseconds(start.duration(to: .now))
        let expected = fixture.action.map { [$0] } ?? []
        func unsupportedCount(_ values: [String]) -> Int {
            values.count { value in draft.actionItems.contains { $0.contains(value) } }
        }
        results.append(
            DraftNotesResult(
                fixture: fixture.id, usefulNote: draft.notes.contains(fixture.note),
                expectedActionItems: draft.actionItems == expected,
                unsupportedActionItems: draft.actionItems.count { !expected.contains($0) },
                unsupportedOwners: unsupportedCount(fixture.unsupportedOwners),
                unsupportedDeadlines: unsupportedCount(fixture.unsupportedDeadlines),
                nonTranscriptActionItems: draft.actionItems.count {
                    fixture.transcript.range(of: $0, options: .literal) == nil
                },
                output: output, notes: draft.notes, actionItems: draft.actionItems, milliseconds: elapsed))
    }
    try printJSON(
        DraftNotesEval(fixtureResults: results, latencyMilliseconds: LatencyStats(results.map(\.milliseconds))))
}

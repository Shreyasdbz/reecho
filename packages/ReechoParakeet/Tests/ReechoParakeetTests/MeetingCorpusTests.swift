// Opt-in runner for scoring Studio's production speaker pipeline on public meeting recordings.
import Foundation
import ReechoCore
import Testing

@testable import ReechoParakeet

@Test(.enabled(if: ProcessInfo.processInfo.environment["REECHO_MEETING_CORPUS"] != nil))
func estimatePublicMeetingTurns() async throws {
    let env = ProcessInfo.processInfo.environment
    let corpus = URL(filePath: try #require(env["REECHO_MEETING_CORPUS"]))
    let models = URL(filePath: try #require(env["REECHO_SPEAKER_MODELS"]))
    let files = FileManager.default
    let temporary = files.temporaryDirectory.appending(path: UUID().uuidString)
    try files.createDirectory(at: temporary, withIntermediateDirectories: true)
    defer { try? files.removeItem(at: temporary) }
    let libraryID = UUID()
    try JSONEncoder().encode(libraryID).write(to: temporary.appending(path: "Reecho Library.json"))
    let store = MemoStore(library: temporary, identity: libraryID, drafts: temporary.appending(path: "Drafts"))
    let inputs = try files.contentsOfDirectory(at: corpus, includingPropertiesForKeys: nil)
        .filter { $0.lastPathComponent.hasSuffix(".Mix-Headset.wav") }
    try #require(!inputs.isEmpty)
    // Prepared regression fixtures can pin the number of annotated voices for each excerpt.
    let countsURL = corpus.appending(path: "expected-speakers.json")
    let counts =
        files.fileExists(atPath: countsURL.path)
        ? try JSONDecoder().decode([String: Int].self, from: Data(contentsOf: countsURL)) : [:]
    try #require(Set(counts.keys).isSubset(of: Set(inputs.map(\.lastPathComponent))))
    for audio in inputs {
        let memo = VoiceMemo(meetingTitle: audio.lastPathComponent)
        try MeetingAudioImport.copy(from: audio, to: store.begin(memo))
        try store.publish(memo)
        let turns = try await MeetingSpeakerModel.estimate(
            entry: MemoEntry(memo: memo, isDraft: false), store: store, models: models)
        if let expected = counts[audio.lastPathComponent] {
            #expect(Set(turns.map(\.speaker)).count == expected, "Speaker count for \(audio.lastPathComponent)")
        }
        try JSONEncoder().encode(turns).write(to: audio.deletingPathExtension().appendingPathExtension("turns.json"))
    }
}

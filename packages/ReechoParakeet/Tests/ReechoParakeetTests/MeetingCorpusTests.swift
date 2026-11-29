// Opt-in runner for scoring Studio's production speaker pipeline on public meeting recordings.
import Foundation
import ReechoCore
import Testing

@testable import ReechoParakeet

@Test(.enabled(if: ProcessInfo.processInfo.environment["REECHO_MEETING_CORPUS"] != nil))
func estimatePublicMeetingTurns() throws {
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
    for audio in inputs {
        let memo = VoiceMemo(meetingTitle: audio.lastPathComponent)
        try MeetingAudioImport.copy(from: audio, to: store.begin(memo))
        try store.publish(memo)
        let turns = try MeetingSpeakerModel.estimate(
            entry: MemoEntry(memo: memo, isDraft: false), store: store, models: models)
        try JSONEncoder().encode(turns).write(to: audio.deletingPathExtension().appendingPathExtension("turns.json"))
    }
}

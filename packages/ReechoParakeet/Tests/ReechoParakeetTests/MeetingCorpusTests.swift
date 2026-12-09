// Opt-in runner for scoring Studio's production speaker pipeline on file-based fixtures.
import Darwin
import Foundation
import ReechoCore
import Testing

@testable import ReechoParakeet

private enum SpeakerEvalVariant: String {
    case shipped, unfiltered
    case embed035, embed025
    case distance050, distance070, distance080
    case stride0075, reembed020, gap003
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["REECHO_MEETING_CORPUS"] != nil))
func estimatePublicMeetingTurns() async throws {
    let env = ProcessInfo.processInfo.environment
    let corpus = URL(filePath: try #require(env["REECHO_MEETING_CORPUS"]))
    let models = URL(filePath: try #require(env["REECHO_SPEAKER_MODELS"]))
    let variant = try #require(SpeakerEvalVariant(rawValue: env["REECHO_SPEAKER_VARIANT"] ?? "shipped"))
    let files = FileManager.default
    let temporary = files.temporaryDirectory.appending(path: UUID().uuidString)
    try files.createDirectory(at: temporary, withIntermediateDirectories: true)
    defer { try? files.removeItem(at: temporary) }
    let libraryID = UUID()
    try JSONEncoder().encode(libraryID).write(to: temporary.appending(path: "Reecho Library.json"))
    let store = MemoStore(library: temporary, identity: libraryID, drafts: temporary.appending(path: "Drafts"))
    let inputs = try files.contentsOfDirectory(at: corpus, includingPropertiesForKeys: nil)
        .filter { $0.lastPathComponent.hasSuffix(".Mix-Headset.wav") }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
    try #require(!inputs.isEmpty)
    // Prepared regression fixtures can pin the number of annotated voices for each excerpt.
    let countsURL = corpus.appending(path: "expected-speakers.json")
    let counts =
        files.fileExists(atPath: countsURL.path)
        ? try JSONDecoder().decode([String: Int].self, from: Data(contentsOf: countsURL)) : [:]
    try #require(Set(counts.keys).isSubset(of: Set(inputs.map(\.lastPathComponent))))
    let clock = ContinuousClock()
    for audio in inputs {
        let memo = VoiceMemo(meetingTitle: audio.lastPathComponent)
        try MeetingAudioImport.copy(from: audio, to: store.begin(memo))
        try store.publish(memo)
        let before = try speakerEvalFootprint()
        let start = clock.now
        let entry = MemoEntry(memo: memo, isDraft: false)
        let turns: [MeetingTurn]
        if variant == .shipped {
            turns = try await MeetingSpeakerModel.estimate(entry: entry, store: store, models: models)
        } else {
            turns = try await MeetingSpeakerModel.estimate(
                entry: entry, store: store, models: models,
                configure: { config in
                    switch variant {
                    case .embed035: config.embedding.minSegmentDurationSeconds = 0.35
                    case .embed025: config.embedding.minSegmentDurationSeconds = 0.25
                    case .distance050: config.clustering.threshold = 1 - 0.50 * 0.50 / 2
                    case .distance070: config.clustering.threshold = 1 - 0.70 * 0.70 / 2
                    case .distance080: config.clustering.threshold = 1 - 0.80 * 0.80 / 2
                    case .stride0075: config.segmentation.stepRatio = 0.075
                    case .reembed020: config.zeroVoteReembed.minDurationSeconds = 0.20
                    case .gap003: config.postProcessing.minGapDurationSeconds = 0.03
                    case .shipped, .unfiltered: break
                    }
                }, filterUnsupported: variant != .unfiltered)
        }
        let (seconds, attoseconds) = start.duration(to: clock.now).components
        let after = try speakerEvalFootprint()
        let elapsed = Double(seconds) + Double(attoseconds) / 1e18
        print(
            "SPEAKER_EVAL \(audio.lastPathComponent) \(elapsed) \(before.current) \(before.peak) \(after.peak)")
        if let expected = counts[audio.lastPathComponent] {
            #expect(Set(turns.map(\.speaker)).count == expected, "Speaker count for \(audio.lastPathComponent)")
        }
        try JSONEncoder().encode(turns).write(to: audio.deletingPathExtension().appendingPathExtension("turns.json"))
    }
}

private func speakerEvalFootprint() throws -> (current: UInt64, peak: UInt64) {
    var info = rusage_info_v4()
    let status = withUnsafeMutablePointer(to: &info) { pointer in
        pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
            proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0)
        }
    }
    try #require(status == 0)
    return (info.ri_phys_footprint, info.ri_lifetime_max_phys_footprint)
}

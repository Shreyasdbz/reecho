// Anonymous diarization ranges. A speaker label describes an acoustic cluster in one recording.
import Foundation

public struct MeetingTurn: Codable, Equatable, Sendable {
    public let speaker: Int
    public let start: TimeInterval
    public let end: TimeInterval

    public init(speaker: Int, start: TimeInterval, end: TimeInterval) {
        self.speaker = speaker
        self.start = start
        self.end = end
    }
}

extension MeetingTurn {
    /// Ignore fleeting clusters when classifying a memo. Two sustained, distinct voices make a meeting.
    public static func hasMultipleSpeakers(_ turns: [MeetingTurn]) -> Bool {
        var durations: [Int: Double] = [:]
        var ends: [Int: Double] = [:]
        for turn in turns.sorted(by: { $0.start < $1.start }) where turn.speaker > 0 {
            let start = max(turn.start, ends[turn.speaker] ?? 0)
            guard start.isFinite, turn.end.isFinite, turn.end > start else { continue }
            durations[turn.speaker, default: 0] += turn.end - start
            ends[turn.speaker] = turn.end
        }
        return durations.values.filter { $0 >= 1.5 }.count >= 2
    }

    /// Assign only when one voice covers most of the passage and another voice covers very little.
    /// Ranges for the same speaker are unioned so chunk overlaps never increase confidence.
    public static func labels(for passages: [MemoPassage], turns: [MeetingTurn]) -> [Int?] {
        let ordered = turns.filter { $0.start < $0.end && $0.speaker > 0 }.sorted { $0.start < $1.start }
        var first = 0
        return passages.map { passage in
            while first < ordered.count && ordered[first].end <= passage.start { first += 1 }
            var totals: [Int: Double] = [:]
            var ends: [Int: Double] = [:]
            for turn in ordered[first...] {
                if turn.start >= passage.end { break }
                let end = min(passage.end, turn.end)
                let start = max(passage.start, turn.start, ends[turn.speaker] ?? passage.start)
                if end > start {
                    totals[turn.speaker, default: 0] += end - start
                    ends[turn.speaker] = end
                }
            }
            let ranked = totals.sorted { $0.value > $1.value }
            let duration = passage.end - passage.start
            guard duration > 0, let best = ranked.first, best.value >= duration * 0.65,
                (ranked.dropFirst().first?.value ?? 0) <= duration * 0.15
            else { return nil }
            return best.key
        }
    }
}

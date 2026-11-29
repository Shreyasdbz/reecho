// Anonymous diarization ranges. A speaker label describes an acoustic cluster in one recording.
import Foundation

public struct MeetingTurn: Codable, Equatable, Sendable {
    public let speaker: Int
    public private(set) var name: String?
    public var displayName: String { name ?? "Speaker \(speaker)" }
    public let start: TimeInterval
    public let end: TimeInterval

    public init(speaker: Int, start: TimeInterval, end: TimeInterval) {
        self.speaker = speaker
        self.start = start
        self.end = end
    }
}

extension MeetingTurn {
    public static func speakerNames(in turns: [MeetingTurn]) -> [Int: String] {
        var names: [Int: String] = [:]
        for turn in turns where turn.name != nil { names[turn.speaker] = turn.name }
        return names
    }

    func named(_ name: String?) -> Self {
        var turn = self
        turn.name = name
        return turn
    }

    /// Transfer a name only when the exact same turns still identify one voice.
    static func carryingNames(from previous: [Self], to estimates: [Self]) -> [Self] {
        let names = speakerNames(in: previous)
        guard !names.isEmpty else { return estimates }
        struct Span: Hashable {
            let start: Double
            let end: Double
        }
        func byIntervals(_ turns: [Self]) -> [[Span]: [Int]] {
            let groups = Dictionary(grouping: turns, by: \.speaker)
            return Dictionary(grouping: groups.keys) { number in
                groups[number, default: []].sorted { ($0.start, $0.end) < ($1.start, $1.end) }
                    .map { Span(start: $0.start, end: $0.end) }
            }
        }
        let old = byIntervals(previous)
        var matched: [Int: String] = [:]
        for (times, speakers) in byIntervals(estimates) {
            if speakers.count == 1, let before = old[times], before.count == 1 {
                matched[speakers[0]] = names[before[0]]
            }
        }
        return estimates.map { $0.named(matched[$0.speaker]) }
    }

    private static let sustainedDuration = 1.5

    /// Suppress an ID heard only once, briefly, entirely under a sustained voice.
    /// A short reply on its own or a voice heard on multiple turns keeps its label.
    public static func supportedEstimates(_ turns: [MeetingTurn]) -> [MeetingTurn] {
        let ordered = turns.sorted { ($0.start, -$0.end, $0.speaker) < ($1.start, -$1.end, $1.speaker) }
        let counts = Dictionary(grouping: ordered, by: \.speaker).mapValues(\.count)
        var coveringEnd = -Double.infinity
        var numbers: [Int: Int] = [:]
        return ordered.compactMap { turn in
            if turn.end - turn.start >= sustainedDuration {
                coveringEnd = max(coveringEnd, turn.end)
            } else if counts[turn.speaker] == 1 && turn.end <= coveringEnd {
                return nil
            }
            let number = numbers[turn.speaker] ?? numbers.count + 1
            numbers[turn.speaker] = number
            return MeetingTurn(speaker: number, start: turn.start, end: turn.end)
        }
    }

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
        return durations.values.filter { $0 >= sustainedDuration }.count >= 2
    }

    /// Apply per-recording names only to passages with a confident label.
    public static func passageNames(for passages: [MemoPassage], turns: [Self]) -> [String?] {
        let names = speakerNames(in: turns)
        return labels(for: passages, turns: turns).map { label in
            label.map { names[$0] ?? "Speaker \($0)" }
        }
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

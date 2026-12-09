// Anonymous diarization ranges. A speaker label describes an acoustic cluster in one recording.
import Foundation

public struct MeetingTurn: Codable, Equatable, Sendable {
    public let speaker: Int
    public private(set) var name: String?
    public var displayName: String { name ?? "Speaker \(speaker)" }
    public let start: TimeInterval
    public let end: TimeInterval
    // A manual assignment references a saved passage instead of contributing acoustic evidence.
    let passageIndex: Int?

    public init(speaker: Int, start: TimeInterval, end: TimeInterval) {
        self.init(speaker: speaker, start: start, end: end, passageIndex: nil)
    }

    init(speaker: Int, start: TimeInterval, end: TimeInterval, passageIndex: Int?) {
        self.speaker = speaker
        self.start = start
        self.end = end
        self.passageIndex = passageIndex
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

    func assigned(to speaker: Int, name: String?) -> Self {
        Self(speaker: speaker, start: start, end: end, passageIndex: passageIndex).named(name)
    }

    /// Display labels for this recording, including unnamed and manually added speakers.
    public static func displayNames(in turns: [Self]) -> [Int: String] {
        var names = speakerNames(in: turns)
        for turn in turns where names[turn.speaker] == nil {
            names[turn.speaker] = turn.displayName
        }
        return names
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
            let groups = Dictionary(grouping: turns.filter { $0.passageIndex == nil }, by: \.speaker)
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
        for turn in turns.sorted(by: { $0.start < $1.start }) where turn.speaker > 0 && turn.passageIndex == nil {
            let start = max(turn.start, ends[turn.speaker] ?? 0)
            guard start.isFinite, turn.end.isFinite, turn.end > start else { continue }
            durations[turn.speaker, default: 0] += turn.end - start
            ends[turn.speaker] = turn.end
        }
        return durations.values.filter { $0 >= sustainedDuration }.count >= 2
    }

    /// A passage's visible speaker label and whether its attribution was explicitly set.
    public struct PassageSpeaker: Equatable, Sendable {
        public let number: Int
        public let name: String
        public let isCorrection: Bool
    }

    /// Read explicit assignments separately from the estimated acoustic ranges.
    public static func passageSpeakers(for passages: [MemoPassage], turns: [Self]) -> [PassageSpeaker?] {
        let names = displayNames(in: turns)
        var assignments: [Int: Int] = [:]
        for turn in turns {
            guard let index = turn.passageIndex, passages.indices.contains(index),
                passages[index].start == turn.start, passages[index].end == turn.end
            else { continue }
            assignments[index] = turn.speaker
        }
        return labels(for: passages, turns: turns).enumerated().map { index, estimate in
            guard let number = assignments[index] ?? estimate, let name = names[number] else { return nil }
            return PassageSpeaker(number: number, name: name, isCorrection: assignments[index] != nil)
        }
    }

    /// Assign only when one voice covers most of the passage and another voice covers very little.
    /// Ranges for the same speaker are unioned so chunk overlaps never increase confidence.
    public static func labels(for passages: [MemoPassage], turns: [MeetingTurn]) -> [Int?] {
        let ordered = turns.filter { $0.passageIndex == nil && $0.start < $0.end && $0.speaker > 0 }
            .sorted { $0.start < $1.start }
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

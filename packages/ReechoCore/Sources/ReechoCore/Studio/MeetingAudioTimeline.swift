// Mix two timestamped mono sources into the Studio recording, keeping a short window for late packets.
import Foundation

public struct MeetingAudioTimeline {
    public enum Source: Hashable { case microphone, application }
    public enum TimelineError: Error { case discontinuity }
    public static let rate = 16_000
    private var pending: [Float] = []
    private var written = 0
    private var ends: [Source: Int] = [:]
    private var levels: [Source: StudioRecordingLevel] = [:]

    public init() {}

    /// Returns samples ready for disk, with half a second of latency for the other source.
    public mutating func add(_ samples: [Float], at frame: Int, from source: Source) throws -> [Float] {
        guard !samples.isEmpty else { return [] }
        guard frame >= 0, frame <= written + pending.count + Self.rate * 5,
            samples.count <= Self.rate * 5
        else { throw TimelineError.discontinuity }
        let end = frame + samples.count
        let start = max(frame, written, ends[source] ?? 0)
        guard start < end else { return [] }
        if end > written + pending.count {
            pending.append(contentsOf: repeatElement(0, count: end - written - pending.count))
        }
        var level = levels[source] ?? StudioRecordingLevel(rate: Double(Self.rate))
        level.advanceSilence(start - (ends[source] ?? start))
        for i in start..<end { pending[i - written] += level.apply(samples[i - frame]) }
        levels[source] = level
        ends[source] = end
        return drain(max(0, pending.count - Self.rate / 2))
    }

    /// Flush both sources before publishing or recovering a stopped recording.
    public mutating func finish() -> [Float] { drain(pending.count) }

    private mutating func drain(_ count: Int) -> [Float] {
        guard count > 0 else { return [] }
        let result = pending.prefix(count).map(StudioRecordingLevel.limit)
        pending.removeFirst(count)
        written += count
        return result
    }
}

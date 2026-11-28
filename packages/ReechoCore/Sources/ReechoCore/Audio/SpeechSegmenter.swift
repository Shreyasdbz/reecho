// SpeechSegmenter.swift
// Cuts a long recording into pieces an engine can take in one pass. Every cut
// is placed in the quietest stretch near the end of the allowed length, which
// in speech is a pause between phrases, so each piece starts and ends the way
// a short dictation does and no word is split when the speaker pauses at all.
// The pieces are contiguous: together they are the whole recording.

/// Splits a recording into consecutive pieces no longer than an engine's single-pass limit.
public struct SpeechSegmenter: Sendable, Equatable {
    /// Longest piece, in seconds.
    public var maximumDuration: Double
    /// The share of `maximumDuration`, counted back from the limit, in which the cut is looked for.
    /// 0.5 means a piece is never shorter than half the limit unless it is the last one.
    public var searchFraction: Double
    /// Length of the stretch whose energy is compared when choosing the cut, in seconds.
    public var pauseDuration: Double
    /// Length of one analysis frame, in seconds.
    public var frameDuration: Double

    public init(
        maximumDuration: Double, searchFraction: Double = 0.5, pauseDuration: Double = 0.2,
        frameDuration: Double = 0.02
    ) {
        self.maximumDuration = maximumDuration
        self.searchFraction = searchFraction
        self.pauseDuration = pauseDuration
        self.frameDuration = frameDuration
    }

    /// The sample ranges of the pieces, in order. One range covering everything when the recording
    /// fits in `maximumDuration`; none for an empty recording or an invalid rate or limit.
    public func segments(of samples: [Float], sampleRate: Double) -> [Range<Int>] {
        let limit = Int(maximumDuration * sampleRate)
        guard !samples.isEmpty, sampleRate > 0, limit > 0 else { return [] }
        var ranges: [Range<Int>] = []
        var start = 0
        while samples.count - start > limit {
            let cut = quietestPoint(
                in: samples, from: start + Int(Double(limit) * (1 - min(1, max(0, searchFraction)))),
                to: start + limit, sampleRate: sampleRate)
            ranges.append(start..<cut)
            start = cut
        }
        ranges.append(start..<samples.count)
        return ranges
    }

    /// The middle of the lowest-energy stretch of `pauseDuration` inside `lower..<upper`. Of equally
    /// quiet stretches the latest wins, so pieces are as long as the limit allows.
    private func quietestPoint(in samples: [Float], from lower: Int, to upper: Int, sampleRate: Double) -> Int {
        let frame = max(1, Int(frameDuration * sampleRate))
        let lower = max(lower, upper - (upper - lower) / frame * frame)
        let energies = stride(from: lower, to: upper, by: frame).map { first in
            samples[first..<first + frame].reduce(Float(0)) { $0 + $1 * $1 }
        }
        let span = min(energies.count, max(1, Int((pauseDuration / frameDuration).rounded())))
        guard span > 0 else { return upper }
        var sum = energies[0..<span].reduce(0, +)
        var best = (sum: sum, first: 0)
        for first in 1..<max(1, energies.count - span + 1) {
            sum += energies[first + span - 1] - energies[first - 1]
            if sum <= best.sum { best = (sum, first) }
        }
        return max(lower + 1, lower + best.first * frame + span * frame / 2)
    }
}

// SpeechSegmenterTests.swift
// Where a long recording is cut for an engine with a single-pass limit.

import Testing

@testable import ReechoCore

@Suite struct SpeechSegmenterTests {
    private let rate = 16_000.0
    private let segmenter = SpeechSegmenter(maximumDuration: 10)

    private func phrases(_ count: Int, seconds: Double, pause: Double) -> [Float] {
        let phrase = Signal.speech(duration: seconds, sampleRate: rate)
        let gap = Signal.silence(duration: pause, sampleRate: rate)
        return Array(Array(repeating: phrase, count: count).joined(separator: gap))
    }

    @Test func recordingWithinTheLimitIsOnePiece() {
        let samples = Signal.speech(duration: 10, sampleRate: rate)
        #expect(segmenter.segments(of: samples, sampleRate: rate) == [0..<samples.count])
    }

    @Test func cutsFallInsideThePauses() {
        // Phrases of 6 s with 0.4 s pauses: the pauses are at 6...6.4, 12.4...12.8 and 18.8...19.2 s.
        let samples = phrases(4, seconds: 6, pause: 0.4)
        let segments = segmenter.segments(of: samples, sampleRate: rate)
        #expect(segments.count == 4)
        let cuts = segments.dropFirst().map { Double($0.lowerBound) / rate }
        for (cut, pause) in zip(cuts, [6.0, 12.4, 18.8]) {
            #expect(cut >= pause && cut <= pause + 0.4)
        }
    }

    @Test func piecesAreContiguousAndNeverLongerThanTheLimit() {
        for samples in [
            phrases(9, seconds: 3.7, pause: 0.3), Signal.speech(duration: 47.3, sampleRate: rate),
            Signal.noise(amplitude: 0.1, duration: 31, sampleRate: rate),
        ] {
            let segments = segmenter.segments(of: samples, sampleRate: rate)
            #expect(segments.first?.lowerBound == 0)
            #expect(segments.last?.upperBound == samples.count)
            for (left, right) in zip(segments, segments.dropFirst()) {
                #expect(left.upperBound == right.lowerBound)
            }
            #expect(segments.allSatisfy { !$0.isEmpty && $0.count <= 160_000 })
            // Only the last piece may be shorter than half the limit.
            #expect(segments.dropLast().allSatisfy { $0.count >= 80_000 })
        }
    }

    @Test func ofEquallyQuietPausesTheLatestIsUsed() {
        // Pauses at 5.5...6 and 8.5...9 s, both digital silence, inside the search span of 5...10 s.
        let samples =
            Signal.speech(duration: 5.5, sampleRate: rate) + Signal.silence(duration: 0.5, sampleRate: rate)
            + Signal.speech(duration: 2.5, sampleRate: rate) + Signal.silence(duration: 0.5, sampleRate: rate)
            + Signal.speech(duration: 4, sampleRate: rate)
        let segments = segmenter.segments(of: samples, sampleRate: rate)
        #expect(segments.count == 2)
        let cut = Double(segments[1].lowerBound) / rate
        #expect(cut >= 8.5 && cut <= 9)
    }

    @Test func emptyAndInvalidInputHaveNoPieces() {
        #expect(segmenter.segments(of: [], sampleRate: rate).isEmpty)
        #expect(segmenter.segments(of: [0.1], sampleRate: 0).isEmpty)
        #expect(SpeechSegmenter(maximumDuration: 0).segments(of: [0.1], sampleRate: rate).isEmpty)
    }

    @Test func worksWhenTheSearchSpanIsShorterThanOneFrame() {
        let tiny = SpeechSegmenter(maximumDuration: 0.001, searchFraction: 0)
        let segments = tiny.segments(of: [Float](repeating: 0.1, count: 100), sampleRate: rate)
        #expect(segments.allSatisfy { !$0.isEmpty && $0.count <= 16 })
        #expect(segments.last?.upperBound == 100)
    }
}

// EdgeTrimmer.swift
// Energy-based voice activity detection used for one purpose: finding where
// speech starts and ends in a finished recording. It removes leading and
// trailing silence and reports recordings with no speech at all. It never
// removes anything between the first and last speech it finds, so a pause in
// the middle of an utterance cannot cut the recording short.

import Foundation

/// Finds the span of a recording that contains speech.
public struct EdgeTrimmer: Sendable, Equatable {
    /// Length of one analysis frame, in seconds.
    public var frameDuration: Double
    /// Sound must stay above the threshold this long to count as speech; shorter bursts (key clicks) are ignored.
    public var minimumSpeechDuration: Double
    /// Audio kept before the first and after the last speech frame, in seconds.
    public var padding: Double
    /// Frames quieter than this are never speech, in dBFS.
    public var absoluteFloor: Float
    /// How far above the recording's own noise floor a frame must be to count as speech, in decibels.
    public var noiseMargin: Float
    /// How far above the noise floor a frame must be to lie inside the kept span once speech has been found,
    /// in decibels.
    public var edgeMargin: Float
    /// Upper limit of the adaptive threshold, in dBFS. Frames at or above this level always count as speech,
    /// so a recording that is speech from start to finish is not mistaken for noise.
    public var thresholdCeiling: Float

    public init(
        frameDuration: Double = 0.02, minimumSpeechDuration: Double = 0.06, padding: Double = 0.15,
        absoluteFloor: Float = -55, noiseMargin: Float = 10, edgeMargin: Float = 4, thresholdCeiling: Float = -30
    ) {
        self.frameDuration = frameDuration
        self.minimumSpeechDuration = minimumSpeechDuration
        self.padding = padding
        self.absoluteFloor = absoluteFloor
        self.noiseMargin = noiseMargin
        self.edgeMargin = edgeMargin
        self.thresholdCeiling = thresholdCeiling
    }

    /// RMS level of each whole analysis frame in dBFS. Samples after the last whole frame are not measured,
    /// so a fragment cannot count as a full frame of speech.
    public func frameLevels(of samples: [Float], sampleRate: Double) -> [Float] {
        let length = frameLength(sampleRate: sampleRate)
        return (0..<samples.count / length).map { frame in
            AudioLevel(samples: samples[frame * length..<(frame + 1) * length]).rmsDecibels
        }
    }

    /// The recording's noise floor in dBFS: the 10th percentile frame level, or `absoluteFloor` when that is higher.
    public func noiseFloor(ofFrameLevels levels: [Float]) -> Float {
        guard !levels.isEmpty else { return absoluteFloor }
        return max(absoluteFloor, levels.sorted()[levels.count / 10])
    }

    /// The level a run of frames must reach for the recording to count as containing speech:
    /// `noiseMargin` above the noise floor, but no higher than `thresholdCeiling`.
    public func threshold(forFrameLevels levels: [Float]) -> Float {
        let floor = noiseFloor(ofFrameLevels: levels)
        return max(floor, min(thresholdCeiling, floor + noiseMargin))
    }

    /// The level that marks the edges once speech has been found: `edgeMargin` above the noise floor,
    /// and never above the detection threshold. Lower than the detection threshold so that quiet word
    /// beginnings and endings are kept.
    public func edgeThreshold(forFrameLevels levels: [Float]) -> Float {
        min(threshold(forFrameLevels: levels), noiseFloor(ofFrameLevels: levels) + edgeMargin)
    }

    /// The sample range from the start of the first speech to the end of the last, padded on both sides,
    /// or `nil` when the recording contains no speech.
    public func speechRange(in samples: [Float], sampleRate: Double) -> Range<Int>? {
        guard sampleRate > 0 else { return nil }
        let levels = frameLevels(of: samples, sampleRate: sampleRate)
        guard Self.runs(in: levels, atOrAbove: threshold(forFrameLevels: levels), minimumLength: framesNeeded) != nil,
            let frames = Self.runs(
                in: levels, atOrAbove: edgeThreshold(forFrameLevels: levels), minimumLength: framesNeeded)
        else { return nil }
        let length = frameLength(sampleRate: sampleRate)
        let pad = Int(padding * sampleRate)
        let end = frames.upperBound == levels.count ? samples.count : frames.upperBound * length + pad
        return max(0, frames.lowerBound * length - pad)..<min(samples.count, end)
    }

    /// The frame range from the start of the first to the end of the last run of at least `minimumLength`
    /// consecutive frames at or above `threshold`, or `nil` when there is no such run.
    static func runs(in levels: [Float], atOrAbove threshold: Float, minimumLength: Int) -> Range<Int>? {
        var first: Int?
        var end = 0
        var runStart = 0
        for index in 0...levels.count {
            if index < levels.count, levels[index] >= threshold { continue }
            if index - runStart >= minimumLength {
                first = first ?? runStart
                end = index
            }
            runStart = index + 1
        }
        return first.map { $0..<end }
    }

    /// Removes leading and trailing silence. Returns an empty array when the recording contains no speech.
    public func trim(_ samples: [Float], sampleRate: Double) -> [Float] {
        guard let range = speechRange(in: samples, sampleRate: sampleRate) else { return [] }
        return Array(samples[range])
    }

    private var framesNeeded: Int {
        max(1, Int((minimumSpeechDuration / frameDuration).rounded(.up)))
    }

    private func frameLength(sampleRate: Double) -> Int {
        max(1, Int(sampleRate * frameDuration))
    }
}

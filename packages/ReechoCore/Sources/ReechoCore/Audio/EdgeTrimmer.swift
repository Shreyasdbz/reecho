// EdgeTrimmer.swift
// Energy-based voice activity detection used for one purpose: finding where
// speech starts and ends in a finished recording. It removes leading and
// trailing silence and reports recordings with no speech at all. It never
// removes anything between the first and last speech it finds, so a pause in
// the middle of an utterance cannot cut the recording short.
//
// Every level that decides whether a recording contains speech is measured
// against the recording itself (its noise floor and its loudest sustained
// sound), not against full scale, so the same recording made with less input
// gain gives the same answer. Speech is told from noise by how far it rises
// above the quietest tenth of the recording, never by how loud it is.
// One level is fixed: loud speech does not lift the floor above -55 dBFS by
// itself, so it cannot hide a much quieter phrase of the same recording.

import Foundation

/// Finds the span of a recording that contains speech.
public struct EdgeTrimmer: Sendable, Equatable {
    /// Length of one analysis frame, in seconds.
    public var frameDuration: Double
    /// Sound must stay above the threshold this long to count as speech; shorter bursts (key clicks) are ignored.
    public var minimumSpeechDuration: Double
    /// Audio kept before the first and after the last speech frame, in seconds.
    public var padding: Double
    /// Lower limit of the noise floor, in dBFS. It stands for the noise of the recording chain itself
    /// (16-bit quantisation is near -98 dBFS), not for a speech level: sound that does not rise
    /// `noiseMargin` above it is indistinguishable from an idle input.
    public var absoluteFloor: Float
    /// The widest span between the loudest sustained sound and the noise floor, in decibels. In a
    /// recording with a lower measured floor (a muted or gated input) the floor is taken to be this far
    /// below the loudest sound, so breaths and room sound around the speech stay outside the kept span.
    public var dynamicRange: Float
    /// The highest floor that `dynamicRange` may set, in dBFS. Loud speech therefore cannot lift the
    /// floor over a quiet phrase of the same recording; only measured noise raises the floor further.
    public var dynamicRangeCeiling: Float
    /// How far above the recording's own noise floor a frame must be to count as speech, in decibels.
    public var noiseMargin: Float
    /// How far above the noise floor a frame must be to lie inside the kept span once speech has been found,
    /// in decibels.
    public var edgeMargin: Float
    /// Upper limit of the adaptive threshold, in dBFS. Frames at or above this level always count as speech,
    /// so a loud recording that is speech from start to finish, with no pause to measure a floor in, is not
    /// mistaken for noise. It only ever lowers the threshold; it is not needed to find quiet speech.
    public var thresholdCeiling: Float

    public init(
        frameDuration: Double = 0.02, minimumSpeechDuration: Double = 0.06, padding: Double = 0.15,
        absoluteFloor: Float = -90, dynamicRange: Float = 40, dynamicRangeCeiling: Float = -55,
        noiseMargin: Float = 10, edgeMargin: Float = 4, thresholdCeiling: Float = -30
    ) {
        self.frameDuration = frameDuration
        self.minimumSpeechDuration = minimumSpeechDuration
        self.padding = padding
        self.absoluteFloor = absoluteFloor
        self.dynamicRange = dynamicRange
        self.dynamicRangeCeiling = dynamicRangeCeiling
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

    /// The loudest level that lasts `minimumSpeechDuration`, in dBFS: the highest level that some run of
    /// that many consecutive frames all reach. A click shorter than that does not raise it.
    public func sustainedPeak(ofFrameLevels levels: [Float]) -> Float {
        let needed = framesNeeded
        guard levels.count >= needed else { return AudioLevel.silenceDecibels }
        return (0...levels.count - needed).reduce(AudioLevel.silenceDecibels) { peak, first in
            max(peak, levels[first..<first + needed].reduce(Float.infinity, min))
        }
    }

    /// The recording's noise floor in dBFS: the 10th percentile frame level, raised to `dynamicRange`
    /// below the loudest sustained sound (at most to `dynamicRangeCeiling`) and to `absoluteFloor` when
    /// those are higher.
    public func noiseFloor(ofFrameLevels levels: [Float]) -> Float {
        guard !levels.isEmpty else { return absoluteFloor }
        let relative = min(dynamicRangeCeiling, sustainedPeak(ofFrameLevels: levels) - dynamicRange)
        return max(absoluteFloor, relative, levels.sorted()[levels.count / 10])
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

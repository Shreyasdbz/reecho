// AudioLevel.swift
// Level metering on sample buffers: RMS and peak of a block, conversion to
// decibels, and a smoothed 0...1 meter value for the recording indicator.

import Foundation

/// The loudness of one block of samples.
public struct AudioLevel: Sendable, Equatable {
    /// Decibel value reported for digital silence.
    public static let silenceDecibels: Float = -160

    /// Root mean square of the block, 0 for an empty block.
    public let rms: Float
    /// Largest absolute sample value in the block.
    public let peak: Float

    public init(rms: Float, peak: Float) {
        self.rms = rms
        self.peak = peak
    }

    /// Measures a block of samples in the range -1...1.
    public init(samples: some Collection<Float>) {
        var sumOfSquares: Float = 0
        var peak: Float = 0
        for sample in samples {
            sumOfSquares += sample * sample
            peak = max(peak, abs(sample))
        }
        self.rms = samples.isEmpty ? 0 : (sumOfSquares / Float(samples.count)).squareRoot()
        self.peak = peak
    }

    /// Converts a linear amplitude to decibels relative to full scale.
    public static func decibels(_ amplitude: Float) -> Float {
        amplitude > 0 ? max(silenceDecibels, 20 * log10(amplitude)) : silenceDecibels
    }

    /// RMS level in dBFS.
    public var rmsDecibels: Float { Self.decibels(rms) }

    /// Peak level in dBFS.
    public var peakDecibels: Float { Self.decibels(peak) }

    /// RMS level mapped linearly in decibels onto 0...1, where `floor` dBFS and below is 0 and 0 dBFS is 1.
    public func normalized(floor: Float = -60) -> Float {
        guard floor < 0 else { return rms > 0 ? 1 : 0 }
        return min(1, max(0, 1 - rmsDecibels / floor))
    }
}

/// Smooths successive block levels into a meter value: rises quickly, falls slowly.
public struct LevelMeter: Sendable, Equatable {
    /// Share of an upward change applied per block, 0...1.
    public var attack: Float
    /// Share of a downward change applied per block, 0...1.
    public var release: Float
    /// dBFS level shown as an empty meter.
    public var floor: Float
    /// Current meter value, 0...1.
    public private(set) var value: Float = 0

    public init(attack: Float = 0.6, release: Float = 0.15, floor: Float = -60) {
        self.attack = attack
        self.release = release
        self.floor = floor
    }

    /// Feeds the level of the next block and returns the updated meter value.
    @discardableResult
    public mutating func update(with level: AudioLevel) -> Float {
        let target = level.normalized(floor: floor)
        value += (target - value) * (target > value ? attack : release)
        return value
    }

    /// Returns the meter to empty.
    public mutating func reset() {
        value = 0
    }
}

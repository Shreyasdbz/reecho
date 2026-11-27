// SyntheticAudio.swift
// Deterministic generated signals for evals that need labelled audio before a
// recorded corpus exists. These are stand-ins with known ground truth, not
// recordings of people.

import Foundation

/// Generators for labelled test signals.
public enum SyntheticAudio {
    /// Converts a level in dBFS to a linear amplitude.
    public static func amplitude(decibels: Double) -> Float {
        Float(pow(10, decibels / 20))
    }

    /// Digital silence.
    public static func silence(duration: Double, sampleRate: Double) -> [Float] {
        [Float](repeating: 0, count: Int(duration * sampleRate))
    }

    /// Uniform white noise with the given RMS level, from a fixed-seed generator so runs are repeatable.
    public static func noise(rmsDecibels: Double, count: Int, seed: UInt64 = 1) -> [Float] {
        // Uniform noise in -a...a has an RMS of a / sqrt(3).
        let peak = amplitude(decibels: rmsDecibels) * Float(3).squareRoot()
        var state = seed
        return (0..<count).map { _ in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return peak * (Float(state >> 40) / Float(1 << 23) - 1)
        }
    }

    /// A voiced-sounding burst: a 150 Hz tone with two harmonics, amplitude modulated at 4 Hz like syllables.
    /// - Parameter peakDecibels: Level of the loudest sample, approximately.
    public static func voiced(peakDecibels: Double, duration: Double, sampleRate: Double) -> [Float] {
        let peak = Double(amplitude(decibels: peakDecibels))
        return (0..<Int(duration * sampleRate)).map { index in
            let time = Double(index) / sampleRate
            let voice = sin(2 * .pi * 150 * time) + 0.5 * sin(2 * .pi * 300 * time) + 0.25 * sin(2 * .pi * 450 * time)
            let syllable = 0.6 + 0.4 * sin(2 * .pi * 4 * time)
            return Float(peak * voice * syllable / 1.75)
        }
    }
}

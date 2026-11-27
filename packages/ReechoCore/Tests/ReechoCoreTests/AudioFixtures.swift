// AudioFixtures.swift
// Deterministic synthetic signals for the audio tests.

import Foundation

@testable import ReechoCore

enum Signal {
    static func sine(frequency: Double, amplitude: Float = 0.5, duration: Double, sampleRate: Double) -> [Float] {
        (0..<Int(duration * sampleRate)).map {
            amplitude * Float(sin(2 * .pi * frequency * Double($0) / sampleRate))
        }
    }

    static func silence(duration: Double, sampleRate: Double) -> [Float] {
        [Float](repeating: 0, count: Int(duration * sampleRate))
    }

    /// Uniform white noise from a fixed-seed generator, so runs are repeatable.
    static func noise(amplitude: Float, duration: Double, sampleRate: Double, seed: UInt64 = 1) -> [Float] {
        var state = seed
        return (0..<Int(duration * sampleRate)).map { _ in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return amplitude * (Float(state >> 40) / Float(1 << 23) - 1)
        }
    }

    /// A voiced-sounding burst: 150 Hz with harmonics, amplitude modulated at a syllable rate.
    static func speech(amplitude: Float = 0.3, duration: Double, sampleRate: Double) -> [Float] {
        (0..<Int(duration * sampleRate)).map { index in
            let time = Double(index) / sampleRate
            let voice = sin(2 * .pi * 150 * time) + 0.5 * sin(2 * .pi * 300 * time) + 0.25 * sin(2 * .pi * 450 * time)
            let syllable = 0.6 + 0.4 * sin(2 * .pi * 4 * time)
            return amplitude * Float(voice * syllable / 1.75)
        }
    }

    static func mix(_ a: [Float], _ b: [Float]) -> [Float] {
        zip(a, b).map { $0 + $1 }
    }
}

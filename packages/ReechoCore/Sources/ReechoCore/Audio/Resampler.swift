// Resampler.swift
// Channel downmixing and sample rate conversion in plain Swift, so the maths
// is testable without audio hardware. Conversion is a Hann-windowed sinc
// low-pass, tabulated per phase when the two rates have a small integer ratio.

import Foundation

/// Converts audio to the mono, fixed-rate form the speech engines expect.
public enum Resampler {
    /// Sample rate the speech engines take, in hertz.
    public static let engineSampleRate: Double = 16_000

    /// Averages interleaved frames down to one channel. A trailing partial frame is dropped.
    public static func downmix(interleaved: [Float], channels: Int) -> [Float] {
        guard channels > 1 else { return interleaved }
        let scale = 1 / Float(channels)
        return (0..<interleaved.count / channels).map { frame in
            var sum: Float = 0
            for channel in 0..<channels {
                sum += interleaved[frame * channels + channel]
            }
            return sum * scale
        }
    }

    /// Converts `samples` from one sample rate to another.
    ///
    /// Content above the lower of the two Nyquist frequencies is filtered out, so downsampling does not alias.
    /// - Parameters:
    ///   - zeroCrossings: Half-width of the filter in sinc zero crossings; higher is sharper and slower.
    /// - Returns: The input unchanged when the rates are equal or either rate is not positive.
    public static func resample(
        _ samples: [Float], from sourceRate: Double, to targetRate: Double, zeroCrossings: Int = 16
    ) -> [Float] {
        guard !samples.isEmpty, sourceRate > 0, targetRate > 0, sourceRate != targetRate else { return samples }
        let ratio = targetRate / sourceRate
        let outputCount = Int((Double(samples.count) * ratio).rounded())
        // Cutoff as a fraction of the source Nyquist frequency, with a small guard band.
        let cutoff = min(1, ratio) * 0.95
        let halfWidth = Double(max(1, zeroCrossings)) / cutoff
        let reach = Int(halfWidth.rounded(.up))
        let phases = phaseCount(sourceRate: sourceRate, targetRate: targetRate)
        let table = phases.map { count in
            (0..<count).map { kernel(offset: Double($0) / Double(count), cutoff: cutoff, halfWidth: halfWidth) }
        }
        let step = phases.map { (source: Int((sourceRate / targetRate * Double($0)).rounded()), target: $0) }

        return (0..<outputCount).map { index in
            let base: Int
            let taps: [Float]
            if let table, let step {
                base = index * step.source / step.target
                taps = table[index * step.source % step.target]
            } else {
                let position = Double(index) / ratio
                base = Int(position.rounded(.down))
                taps = kernel(offset: position - Double(base), cutoff: cutoff, halfWidth: halfWidth)
            }
            let first = max(0, base - reach)
            let last = min(samples.count - 1, base + reach)
            guard first <= last else { return 0 }
            var sum: Float = 0
            for input in first...last {
                sum += samples[input] * taps[input - base + reach]
            }
            return sum
        }
    }

    /// Number of distinct filter phases when both rates are whole numbers with a small ratio, otherwise `nil`.
    static func phaseCount(sourceRate: Double, targetRate: Double, limit: Int = 2048) -> Int? {
        guard sourceRate == sourceRate.rounded(), targetRate == targetRate.rounded(),
            sourceRate < 1e9, targetRate < 1e9
        else { return nil }
        var (a, b) = (Int(sourceRate), Int(targetRate))
        while b != 0 { (a, b) = (b, a % b) }
        let count = Int(targetRate) / a
        return count <= limit ? count : nil
    }

    /// Filter taps for an output sample lying `offset` (0..<1) input samples after its base input sample.
    /// Tap `k` applies to input sample `base + k - reach`. Taps sum to 1 so level is preserved.
    static func kernel(offset: Double, cutoff: Double, halfWidth: Double) -> [Float] {
        let reach = Int(halfWidth.rounded(.up))
        let weights = (-reach...reach).map { tap -> Double in
            let distance = Double(tap) - offset
            guard abs(distance) < halfWidth else { return 0 }
            let window = 0.5 * (1 + cos(.pi * distance / halfWidth))
            let phase = .pi * cutoff * distance
            return window * (phase == 0 ? 1 : sin(phase) / phase)
        }
        let total = weights.reduce(0, +)
        return weights.map { Float($0 / total) }
    }
}

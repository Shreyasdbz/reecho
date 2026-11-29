// Raise quiet Studio sources independently without applying fixed attenuation to audible signals.
import Foundation

#if os(macOS)
    import AVFoundation
    import Darwin
#endif

/// Streaming gain for one Studio source.
public struct StudioRecordingLevel {
    private let attack: Float
    private let release: Float
    private var power: Float = 0
    private var peak: Float = 0

    public init(rate: Double) {
        attack = Float(1 - exp(-1 / (rate * 0.015)))
        release = Float(1 - exp(-1 / (rate * 0.25)))
    }

    mutating func advanceSilence(_ frames: Int) {
        power *= pow(1 - release, Float(frames))
        peak *= pow(1 - attack, Float(frames))
    }

    mutating func apply(_ sample: Float) -> Float {
        guard sample.isFinite else { return 0 }
        let energy = min(1, sample * sample)
        power += (energy - power) * (energy > power ? attack : release)
        peak = max(abs(sample), peak * (1 - attack))
        let rms = power.squareRoot()
        // Do not chase the noise floor. Fade in the boost between -60 and -54 dBFS.
        guard rms > 0.001 && rms < 0.063 else { return sample }
        let activity = min(1, (rms - 0.001) / 0.001)
        let gain = min(16, 0.063 / rms)
        return sample * min(1 + activity * (gain - 1), max(1, 0.09 / peak))
    }

    static func limit(_ sample: Float) -> Float {
        let excess = abs(sample) - 0.9
        guard excess > 0 else { return sample }
        let magnitude: Float = 0.9 + 0.1 * (excess / (0.1 + excess))
        return sample < 0 ? -magnitude : magnitude
    }

    /// Apply the same gain and peak limiting used for a saved microphone-only recording.
    public mutating func microphoneSamples(_ samples: [Float]) -> [Float] {
        samples.map { Self.limit(apply($0)) }
    }
}

#if os(macOS)
    /// Levels a closed local microphone draft before publishing it. A failed pass keeps the original audio.
    public enum StudioMicrophonePreparation {
        /// Rewrite the draft with bounded gain, preserving its frame count and file format.
        public static func prepareDraft(at url: URL) throws {
            try prepareDraft(at: url, commit: renameDraft)
        }

        static func prepareDraft(at url: URL, commit: (URL, URL) throws -> Void) throws {
            let temporary = url.deletingLastPathComponent().appendingPathComponent(".\(UUID()).caf")
            defer { try? FileManager.default.removeItem(at: temporary) }
            try writeLeveledAudio(from: url, to: temporary)
            try commit(temporary, url)
        }

        private static func renameDraft(_ temporary: URL, _ destination: URL) throws {
            try temporary.withUnsafeFileSystemRepresentation { source in
                try destination.withUnsafeFileSystemRepresentation { target in
                    guard let source, let target else { throw POSIXError(.EINVAL) }
                    guard Darwin.rename(source, target) == 0 else {
                        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                    }
                }
            }
        }

        private static func writeLeveledAudio(from url: URL, to output: URL) throws {
            let reader = try AVAudioFile(forReading: url)
            let format = reader.processingFormat
            guard (1...2).contains(format.channelCount), format.sampleRate > 0, reader.length > 0,
                let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16_384),
                let channels = buffer.floatChannelData
            else { throw MemoError.invalidAudio }
            let writer = try AVAudioFile(forWriting: output, settings: reader.fileFormat.settings)
            var levels = Array(
                repeating: StudioRecordingLevel(rate: format.sampleRate), count: Int(format.channelCount))
            while reader.framePosition < reader.length {
                try reader.read(into: buffer)
                guard buffer.frameLength > 0 else { throw MemoError.invalidAudio }
                for channel in levels.indices {
                    for frame in 0..<Int(buffer.frameLength) {
                        let sample = levels[channel].apply(channels[channel][frame])
                        channels[channel][frame] = StudioRecordingLevel.limit(sample)
                    }
                }
                try writer.write(from: buffer)
            }
        }
    }
#endif

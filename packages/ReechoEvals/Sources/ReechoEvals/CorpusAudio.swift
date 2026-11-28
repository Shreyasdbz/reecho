// CorpusAudio.swift
// Turns a manifest recording into samples. Fetched files are read through a
// loader the caller supplies; everything derived from them (clips, noise
// mixes, gain changes, concatenations, generated silence and noise) is plain
// arithmetic here, so derived recordings are the same on every machine.

import Foundation
import ReechoCore

/// Why the audio of a recording could not be built.
public enum CorpusAudioError: Error, Equatable {
    /// The manifest entry lacks a field its kind needs.
    case missingField(recording: String, field: String)
    /// Two files that must share a sample rate do not.
    case sampleRateMismatch(recording: String)
}

/// Builds the samples of corpus recordings.
public enum CorpusAudio {
    /// Reads a fetched file by its manifest identifier.
    public typealias Loader = (String) throws -> PipelinePayload

    /// The samples of `recording`, at the sample rate of its files (16 kHz for generated audio).
    public static func payload(for recording: CorpusManifest.Recording, load: Loader) throws -> PipelinePayload {
        let audio = recording.audio
        func need<T>(_ value: T?, _ field: String) throws -> T {
            guard let value else { throw CorpusAudioError.missingField(recording: recording.id, field: field) }
            return value
        }
        var result: PipelinePayload
        switch audio.kind {
        case .file:
            let source = try load(try need(audio.file, "file"))
            result = PipelinePayload(
                samples: clip(source.samples, rate: source.sampleRate, start: audio.start, duration: audio.duration),
                sampleRate: source.sampleRate)
        case .gain:
            let source = try load(try need(audio.file, "file"))
            let factor = SyntheticAudio.amplitude(decibels: try need(audio.gainDB, "gainDB"))
            result = PipelinePayload(samples: source.samples.map { $0 * factor }, sampleRate: source.sampleRate)
        case .mix:
            let speech = try load(try need(audio.speech, "speech"))
            let noise = try load(try need(audio.noise, "noise"))
            let resampled = Resampler.resample(noise.samples, from: noise.sampleRate, to: speech.sampleRate)
            let offset = Int((audio.noiseOffset ?? 0) * speech.sampleRate)
            result = PipelinePayload(
                samples: mix(
                    speech: speech.samples, noise: Array(resampled.dropFirst(offset)),
                    snrDecibels: try need(audio.snrDB, "snrDB")),
                sampleRate: speech.sampleRate)
        case .concatenate:
            let parts = try need(audio.files, "files").map(load)
            let rate = parts.first?.sampleRate ?? Resampler.engineSampleRate
            guard parts.allSatisfy({ $0.sampleRate == rate }) else {
                throw CorpusAudioError.sampleRateMismatch(recording: recording.id)
            }
            let gap = SyntheticAudio.silence(duration: audio.gap ?? 0, sampleRate: rate)
            result = PipelinePayload(
                samples: Array(parts.map(\.samples).joined(separator: gap)), sampleRate: rate)
        case .silence:
            let rate = Resampler.engineSampleRate
            result = PipelinePayload(
                samples: SyntheticAudio.silence(duration: try need(audio.duration, "duration"), sampleRate: rate),
                sampleRate: rate)
        case .whiteNoise:
            let rate = Resampler.engineSampleRate
            result = PipelinePayload(
                samples: SyntheticAudio.noise(
                    rmsDecibels: try need(audio.rmsDB, "rmsDB"),
                    count: Int(try need(audio.duration, "duration") * rate), seed: audio.seed ?? 1),
                sampleRate: rate)
        }
        result.language = recording.language
        return result
    }

    /// The part of `samples` from `start` seconds lasting `duration` seconds; the whole when both are `nil`.
    static func clip(_ samples: [Float], rate: Double, start: Double?, duration: Double?) -> [Float] {
        let first = min(samples.count, Int((start ?? 0) * rate))
        let count = duration.map { Int($0 * rate) } ?? samples.count
        return Array(samples[first..<min(samples.count, first + count)])
    }

    /// Root mean square of `samples`; 0 for none.
    static func rms(_ samples: [Float]) -> Float {
        guard !samples.isEmpty else { return 0 }
        return (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
    }

    /// `speech` plus `noise` scaled so that speech RMS over noise RMS is `snrDecibels`. The noise is
    /// repeated when it is shorter than the speech, and the sum is scaled down if it would clip.
    static func mix(speech: [Float], noise: [Float], snrDecibels: Double) -> [Float] {
        let noiseLevel = rms(noise)
        guard noiseLevel > 0, !speech.isEmpty else { return speech }
        let factor = rms(speech) / (noiseLevel * SyntheticAudio.amplitude(decibels: snrDecibels))
        let mixed = speech.indices.map { speech[$0] + factor * noise[$0 % noise.count] }
        let peak = mixed.reduce(0) { max($0, abs($1)) }
        return peak > 1 ? mixed.map { $0 / peak } : mixed
    }
}

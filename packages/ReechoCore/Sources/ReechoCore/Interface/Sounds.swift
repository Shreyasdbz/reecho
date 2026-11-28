// Sounds.swift
// The four sound cues: which one a session transition plays, what each one
// is made of, and the synthesizer that renders them. The cues are generated
// here from sine partials, so the app ships no audio files and every sound is
// original (docs/design/pill-motion-sound.md).

import Foundation

/// The sounds the app makes.
public enum SoundCue: String, Sendable, CaseIterable {
    case start
    case stop
    case error
    case cancel
}

/// Chooses the cue for a session transition.
public enum SoundPlan {
    /// - Parameter capturesAudio: `false` for paste-last and debug insertions: nothing is recorded,
    ///   so there is no start or stop to mark, but a failure is still announced.
    /// - Returns: The cue to play, or `nil` for a silent transition.
    public static func cue(for transition: DictationTransition, capturesAudio: Bool = true) -> SoundCue? {
        switch (transition.from, transition.to) {
        case (_, .failed): .error
        case (_, .recording): capturesAudio ? .start : nil
        case (.recording, .processing): capturesAudio ? .stop : nil
        case (.recording, .idle): capturesAudio ? .cancel : nil
        default: nil
        }
    }
}

/// One decaying sine partial of a cue.
public struct ToneNote: Sendable, Equatable {
    /// Hertz at the start of the note.
    public let frequency: Double
    /// Hertz at the end of the note; differs from `frequency` for a glide.
    public let endFrequency: Double
    /// Seconds from the start of the cue.
    public let start: Double
    /// Seconds the note sounds.
    public let duration: Double
    /// Peak amplitude, 0...1.
    public let gain: Double

    public init(frequency: Double, endFrequency: Double? = nil, start: Double, duration: Double, gain: Double) {
        self.frequency = frequency
        self.endFrequency = endFrequency ?? frequency
        self.start = start
        self.duration = duration
        self.gain = gain
    }
}

/// The notes of each cue. All four are built on D so they belong together: start and stop are the
/// same fifth (D5, A5) rising and falling, cancel slides from that D down to the A below, and
/// error is the D an octave lower stepping down a major third. All are short and quiet: none
/// passes 0.2 of full scale.
public enum SoundDesign {
    /// The notes of a cue.
    public static func notes(for cue: SoundCue) -> [ToneNote] {
        switch cue {
        case .start:
            // D5 then A5, overlapping: "go". No longer than before, so no more speech is cut.
            [
                ToneNote(frequency: 587.33, start: 0, duration: 0.07, gain: 0.13),
                ToneNote(frequency: 880, start: 0.04, duration: 0.08, gain: 0.12),
            ]
        case .stop:
            // The same two notes falling, the last one left to ring a little longer: "got it".
            [
                ToneNote(frequency: 880, start: 0, duration: 0.07, gain: 0.11),
                ToneNote(frequency: 587.33, start: 0.045, duration: 0.12, gain: 0.13),
            ]
        case .error:
            // D4 then B flat 3: low and slower, unmistakably not the stop cue, still not an alarm.
            [
                ToneNote(frequency: 293.66, start: 0, duration: 0.12, gain: 0.15),
                ToneNote(frequency: 233.08, start: 0.11, duration: 0.18, gain: 0.15),
            ]
        case .cancel:
            // One note sliding from D5 down to A4: "dropped". The quietest of the four.
            [ToneNote(frequency: 587.33, endFrequency: 440, start: 0, duration: 0.12, gain: 0.10)]
        }
    }

    /// Seconds from the start of a cue to the end of its last note.
    public static func duration(of cue: SoundCue) -> Double {
        notes(for: cue).map { $0.start + $0.duration }.max() ?? 0
    }

    /// Seconds cut from the start of a recording so the start cue cannot be in it: the cue itself
    /// plus time for the output device to finish playing it. Nothing is cut when sounds are off.
    public static func recordingLeadIn(soundsEnabled: Bool, outputLatency: Double = 0.04) -> Double {
        soundsEnabled ? duration(of: .start) + outputLatency : 0
    }
}

/// Renders notes to samples and samples to a WAV file in memory.
public enum ToneSynthesizer {
    /// Seconds a note takes to reach full level.
    static let attackTime = 0.006
    /// How fast a note dies away; higher is more percussive.
    static let decay = 3.2

    /// Mono samples in -1...1.
    public static func render(_ notes: [ToneNote], sampleRate: Double = 44_100) -> [Float] {
        guard sampleRate > 0, let length = notes.map({ $0.start + $0.duration }).max(), length > 0 else { return [] }
        var samples = [Float](repeating: 0, count: Int((length * sampleRate).rounded(.up)))
        for note in notes where note.duration > 0 {
            let first = Int(note.start * sampleRate)
            let count = Int(note.duration * sampleRate)
            var phase = 0.0
            for offset in 0..<count where first + offset < samples.count {
                let progress = Double(offset) / Double(count)
                let frequency = note.frequency + (note.endFrequency - note.frequency) * progress
                phase += 2 * Double.pi * frequency / sampleRate
                let seconds = Double(offset) / sampleRate
                // A raised-cosine attack and a decay that falls like a struck bar and reaches
                // silence exactly at the end: soft onset, no clicks.
                let attack = seconds < attackTime ? 0.5 - 0.5 * cos(Double.pi * seconds / attackTime) : 1
                let release = exp(-decay * progress) * (1 - progress)
                // Small second and third harmonics, the third dying first, so the tone is rounder
                // than a sine without becoming bright.
                let wave = sin(phase) + 0.12 * sin(2 * phase) + 0.04 * (1 - progress) * sin(3 * phase)
                samples[first + offset] += Float(note.gain * attack * release * wave / 1.16)
            }
        }
        return samples
    }

    /// The samples of a cue.
    public static func samples(for cue: SoundCue, sampleRate: Double = 44_100) -> [Float] {
        render(SoundDesign.notes(for: cue), sampleRate: sampleRate)
    }

    /// A 16-bit mono PCM WAV file holding `samples`.
    public static func wave(_ samples: [Float], sampleRate: Double = 44_100) -> Data {
        func bytes<T: FixedWidthInteger>(_ value: T) -> [UInt8] {
            withUnsafeBytes(of: value.littleEndian) { Array($0) }
        }
        let dataSize = UInt32(samples.count * 2)
        let rate = UInt32(sampleRate)
        var file: [UInt8] = Array("RIFF".utf8) + bytes(36 + dataSize) + Array("WAVEfmt ".utf8)
        file += bytes(UInt32(16)) + bytes(UInt16(1)) + bytes(UInt16(1)) + bytes(rate) + bytes(rate * 2)
        file += bytes(UInt16(2)) + bytes(UInt16(16)) + Array("data".utf8) + bytes(dataSize)
        for sample in samples {
            file += bytes(Int16((max(-1, min(1, sample)) * Float(Int16.max)).rounded()))
        }
        return Data(file)
    }
}

/// How loud the cues play, as the setting stores it.
public enum SoundVolume {
    /// Used until the user moves the slider: the cues at the level they were designed for.
    public static let standard = 0.7

    /// A stored or entered value brought into 0...1; anything unreadable is the standard level.
    public static func clamped(_ value: Double?) -> Double {
        guard let value, value.isFinite else { return standard }
        return min(1, max(0, value))
    }
}

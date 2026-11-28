// SoundTests.swift
// Which cue a transition plays, and that the synthesized cues are short,
// quiet, click-free and valid WAV data.

import Foundation
import Testing

@testable import ReechoCore

@Suite struct SoundTests {
    private func cue(
        _ from: DictationState, _ event: DictationEvent, _ to: DictationState, capturesAudio: Bool = true
    ) -> SoundCue? {
        SoundPlan.cue(for: DictationTransition(from: from, event: event, to: to), capturesAudio: capturesAudio)
    }

    @Test func choosesTheCue() {
        #expect(cue(.idle, .startRequested, .recording) == .start)
        #expect(cue(.recording, .stopRequested, .processing) == .stop)
        #expect(cue(.recording, .cancelRequested, .idle) == .cancel)
        #expect(cue(.recording, .failure(reason: "x"), .failed(reason: "x")) == .error)
        #expect(cue(.processing, .transcriptReady, .inserting) == nil)
        #expect(cue(.inserting, .insertionFinished, .idle) == nil)
        #expect(cue(.processing, .cancelRequested, .idle) == nil)
        #expect(cue(.failed(reason: "x"), .reset, .idle) == nil)
    }

    @Test func aSessionWithoutARecordingOnlyAnnouncesFailure() {
        #expect(cue(.idle, .startRequested, .recording, capturesAudio: false) == nil)
        #expect(cue(.recording, .stopRequested, .processing, capturesAudio: false) == nil)
        #expect(cue(.recording, .cancelRequested, .idle, capturesAudio: false) == nil)
        #expect(cue(.inserting, .failure(reason: "x"), .failed(reason: "x"), capturesAudio: false) == .error)
    }

    @Test func cuesAreShortAndQuiet() {
        for cue in SoundCue.allCases {
            let samples = ToneSynthesizer.samples(for: cue)
            let duration = SoundDesign.duration(of: cue)
            #expect(duration > 0.05 && duration <= 0.3)
            #expect(samples.count == Int((duration * 44_100).rounded(.up)))
            let peak = samples.map(abs).max() ?? 0
            #expect(peak > 0.02 && peak <= 0.2)
            // Starts and ends at silence, so there is no click.
            #expect(abs(samples[0]) < 0.001)
            #expect(abs(samples[samples.count - 1]) < 0.001)
        }
        #expect(Set(SoundCue.allCases.map { ToneSynthesizer.samples(for: $0) }).count == 4)
    }

    @Test func theLeadInCoversTheStartCue() {
        #expect(SoundDesign.recordingLeadIn(soundsEnabled: false) == 0)
        #expect(SoundDesign.recordingLeadIn(soundsEnabled: true) > SoundDesign.duration(of: .start))
        #expect(SoundDesign.recordingLeadIn(soundsEnabled: true, outputLatency: 0) == SoundDesign.duration(of: .start))
    }

    @Test func rendersNothingForNothing() {
        #expect(ToneSynthesizer.render([]).isEmpty)
        #expect(ToneSynthesizer.render([ToneNote(frequency: 440, start: 0, duration: 0, gain: 1)]).isEmpty)
        #expect(ToneSynthesizer.render(SoundDesign.notes(for: .start), sampleRate: 0).isEmpty)
        let glide = ToneNote(frequency: 400, endFrequency: 200, start: 0, duration: 0.1, gain: 0.1)
        #expect(glide.endFrequency == 200)
        #expect(ToneNote(frequency: 400, start: 0, duration: 0.1, gain: 0.1).endFrequency == 400)
    }

    @Test func writesAWaveFile() {
        let data = ToneSynthesizer.wave([0, 1, -1, 2], sampleRate: 8000)
        #expect(data.count == 44 + 8)
        #expect(String(decoding: data.prefix(4), as: UTF8.self) == "RIFF")
        #expect(String(decoding: data[8..<16], as: UTF8.self) == "WAVEfmt ")
        #expect(Array(data[24..<28]) == [0x40, 0x1F, 0, 0])
        #expect(Array(data[40..<44]) == [8, 0, 0, 0])
        #expect(Array(data[44...]) == [0, 0, 0xFF, 0x7F, 0x01, 0x80, 0xFF, 0x7F])
    }
}

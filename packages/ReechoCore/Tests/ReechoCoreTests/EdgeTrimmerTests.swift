import Foundation
import Testing

@testable import ReechoCore

@Suite struct EdgeTrimmerTests {
    private let rate = 16_000.0
    private let trimmer = EdgeTrimmer()

    private func seconds(_ range: Range<Int>) -> (start: Double, end: Double) {
        (Double(range.lowerBound) / rate, Double(range.upperBound) / rate)
    }

    @Test func trimsLeadingAndTrailingSilenceKeepingPadding() throws {
        let samples =
            Signal.silence(duration: 1, sampleRate: rate) + Signal.speech(duration: 2, sampleRate: rate)
            + Signal.silence(duration: 1.5, sampleRate: rate)
        let range = try #require(trimmer.speechRange(in: samples, sampleRate: rate))
        let (start, end) = seconds(range)
        #expect(abs(start - 0.85) < 0.03)
        #expect(abs(end - 3.15) < 0.03)
        #expect(trimmer.trim(samples, sampleRate: rate).count == range.count)
    }

    @Test(arguments: [0.5, 3.0, 5.0, 30.0])
    func pauseInTheMiddleIsNeverRemoved(pause: Double) throws {
        let first = Signal.speech(duration: 1, sampleRate: rate)
        let second = Signal.speech(amplitude: 0.2, duration: 1, sampleRate: rate)
        let samples =
            Signal.silence(duration: 0.5, sampleRate: rate) + first + Signal.silence(duration: pause, sampleRate: rate)
            + second + Signal.silence(duration: 0.5, sampleRate: rate)
        let range = try #require(trimmer.speechRange(in: samples, sampleRate: rate))
        let (start, end) = seconds(range)
        #expect(start <= 0.5)
        #expect(end >= 2.5 + pause)
        // Everything between the two utterances is intact, sample for sample.
        let trimmed = trimmer.trim(samples, sampleRate: rate)
        let offset = Int(0.5 * rate) - range.lowerBound
        #expect(Array(trimmed[offset..<offset + first.count]) == first)
        let secondOffset = offset + first.count + Int(pause * rate)
        #expect(Array(trimmed[secondOffset..<secondOffset + second.count]) == second)
    }

    @Test func pauseInNoisyRecordingIsNeverRemoved() throws {
        let speech =
            Signal.silence(duration: 1, sampleRate: rate) + Signal.speech(duration: 1, sampleRate: rate)
            + Signal.silence(duration: 4, sampleRate: rate) + Signal.speech(duration: 1, sampleRate: rate)
            + Signal.silence(duration: 1, sampleRate: rate)
        let samples = Signal.mix(speech, Signal.noise(amplitude: 0.01, duration: 8, sampleRate: rate))
        let (start, end) = seconds(try #require(trimmer.speechRange(in: samples, sampleRate: rate)))
        #expect(start > 0.7 && start <= 1)
        #expect(end >= 7 && end < 7.3)
    }

    @Test func digitalSilenceHasNoSpeech() {
        let samples = Signal.silence(duration: 3, sampleRate: rate)
        #expect(trimmer.speechRange(in: samples, sampleRate: rate) == nil)
        #expect(trimmer.trim(samples, sampleRate: rate).isEmpty)
    }

    @Test(arguments: [Float(0.0005), 0.003, 0.02])
    func steadyBackgroundNoiseHasNoSpeech(amplitude: Float) {
        let samples = Signal.noise(amplitude: amplitude, duration: 3, sampleRate: rate)
        #expect(trimmer.speechRange(in: samples, sampleRate: rate) == nil)
    }

    @Test func emptyAndInvalidInputHaveNoSpeech() {
        #expect(trimmer.speechRange(in: [], sampleRate: rate) == nil)
        #expect(trimmer.speechRange(in: [0.5, 0.5], sampleRate: 0) == nil)
        #expect(trimmer.threshold(forFrameLevels: []) == -80)
    }

    @Test func shortClickIsNotSpeech() {
        var samples = Signal.silence(duration: 2, sampleRate: rate)
        for index in 8_000..<8_320 { samples[index] = 0.9 }
        #expect(trimmer.speechRange(in: samples, sampleRate: rate) == nil)
    }

    @Test func clickBeforeSpeechIsTrimmedAway() throws {
        var samples =
            Signal.silence(duration: 1, sampleRate: rate) + Signal.speech(duration: 1, sampleRate: rate)
            + Signal.silence(duration: 0.5, sampleRate: rate)
        for index in 1_600..<1_920 { samples[index] = 0.9 }
        let (start, _) = seconds(try #require(trimmer.speechRange(in: samples, sampleRate: rate)))
        #expect(start > 0.8)
    }

    @Test func recordingThatIsAllSpeechIsKeptWhole() throws {
        let samples = Signal.speech(duration: 1.234, sampleRate: rate)
        let range = try #require(trimmer.speechRange(in: samples, sampleRate: rate))
        #expect(range == 0..<samples.count)
    }

    @Test func quietSpeechAboveTheNoiseFloorIsKept() throws {
        let speech =
            Signal.silence(duration: 1, sampleRate: rate)
            + Signal.speech(amplitude: 0.02, duration: 1, sampleRate: rate)
            + Signal.silence(duration: 1, sampleRate: rate)
        let samples = Signal.mix(speech, Signal.noise(amplitude: 0.001, duration: 3, sampleRate: rate))
        let (start, end) = seconds(try #require(trimmer.speechRange(in: samples, sampleRate: rate)))
        #expect(start > 0.7 && start <= 1)
        #expect(end >= 2 && end < 2.3)
    }

    /// Issue #29: the same recording made with less input gain must give the same span.
    @Test(arguments: [Float(-25), -40, -50])
    func speechIsFoundAtAnyRecordingLevel(gain: Float) throws {
        let speech =
            Signal.silence(duration: 1, sampleRate: rate) + Signal.speech(duration: 1, sampleRate: rate)
            + Signal.silence(duration: 1, sampleRate: rate)
        let samples = Signal.mix(speech, Signal.noise(amplitude: 0.003, duration: 3, sampleRate: rate))
        let factor = Float(pow(10, Double(gain) / 20))
        let expected = try #require(trimmer.speechRange(in: samples, sampleRate: rate))
        #expect(trimmer.speechRange(in: samples.map { $0 * factor }, sampleRate: rate) == expected)
    }

    /// Speech attenuated over digital silence, as in the corpus's `quiet-40db` recordings.
    @Test func attenuatedSpeechOverDigitalSilenceIsKept() throws {
        let samples =
            Signal.silence(duration: 1, sampleRate: rate)
            + Signal.speech(amplitude: 0.003, duration: 1, sampleRate: rate)
            + Signal.silence(duration: 1, sampleRate: rate)
        let (start, end) = seconds(try #require(trimmer.speechRange(in: samples, sampleRate: rate)))
        #expect(start > 0.7 && start <= 1)
        #expect(end >= 2 && end < 2.3)
    }

    /// A phrase far quieter than the loudest speech of the same recording, but above the level that
    /// marked the edges before the floor became relative (-51 dBFS), is still inside the kept span.
    @Test func quietPhraseBesideLoudSpeechIsKept() throws {
        let loud = Signal.speech(amplitude: 0.9, duration: 1, sampleRate: rate)
        let quiet = Signal.speech(amplitude: 0.012, duration: 1, sampleRate: rate)
        let gap = Signal.silence(duration: 0.5, sampleRate: rate)
        let closing = gap + loud + gap + quiet + Signal.silence(duration: 1, sampleRate: rate)
        #expect(seconds(try #require(trimmer.speechRange(in: closing, sampleRate: rate))).end > 2.9)
        let opening = Signal.silence(duration: 1, sampleRate: rate) + quiet + gap + loud + gap
        #expect(seconds(try #require(trimmer.speechRange(in: opening, sampleRate: rate))).start < 1.1)
    }

    @Test func signalBelowTheSilenceFloorHasNoSpeech() {
        let samples =
            Signal.silence(duration: 1, sampleRate: rate)
            + Signal.speech(amplitude: 0.00003, duration: 1, sampleRate: rate)
        #expect(trimmer.speechRange(in: samples, sampleRate: rate) == nil)
    }

    @Test func worksAtOtherSampleRatesAndPaddingSettings() throws {
        let samples =
            Signal.silence(duration: 1, sampleRate: 48_000) + Signal.speech(duration: 1, sampleRate: 48_000)
            + Signal.silence(duration: 1, sampleRate: 48_000)
        let tight = EdgeTrimmer(padding: 0)
        let range = try #require(tight.speechRange(in: samples, sampleRate: 48_000))
        #expect(abs(Double(range.lowerBound) / 48_000 - 1) < 0.03)
        #expect(abs(Double(range.upperBound) / 48_000 - 2) < 0.03)
    }

    @Test func thresholdsFollowTheNoiseFloorWithinLimits() {
        let quiet = [Float](repeating: -160, count: 7)
        let loud = [Float](repeating: -20, count: 3)
        // A floor below the dynamic range is taken to be 40 dB under the loudest sustained sound.
        #expect(trimmer.noiseFloor(ofFrameLevels: quiet + loud) == -60)
        #expect(trimmer.threshold(forFrameLevels: quiet + loud) == -50)
        #expect(trimmer.edgeThreshold(forFrameLevels: quiet + loud) == -56)
        // Louder speech does not lift the floor past -55 dBFS; measured noise still does.
        let shout = [Float](repeating: -5, count: 3)
        #expect(trimmer.noiseFloor(ofFrameLevels: quiet + shout) == -55)
        #expect(trimmer.edgeThreshold(forFrameLevels: quiet + shout) == -51)
        // The same recording 40 dB down: every level moves with it.
        let faint = [Float](repeating: -60, count: 3)
        #expect(trimmer.threshold(forFrameLevels: quiet + faint) == -80)
        #expect(trimmer.edgeThreshold(forFrameLevels: quiet + faint) == -86)
        #expect(trimmer.threshold(forFrameLevels: [-50, -50, -50, -50, -20, -20, -20]) == -40)
        #expect(trimmer.edgeThreshold(forFrameLevels: [-50, -50, -50, -50, -20, -20, -20]) == -46)
        #expect(trimmer.threshold(forFrameLevels: [-38, -38, -38, -20, -20, -20]) == -30)
        // Noise louder than the ceiling: only what stands out from it can be speech.
        #expect(trimmer.threshold(forFrameLevels: [-20, -20, -20]) == -20)
        #expect(trimmer.edgeThreshold(forFrameLevels: [-20, -20, -20]) == -20)
        // Nothing sustained: the floor is the limit of the recording chain.
        #expect(trimmer.noiseFloor(ofFrameLevels: []) == -90)
        #expect(trimmer.noiseFloor(ofFrameLevels: [-160, -20]) == -90)
        #expect(trimmer.threshold(forFrameLevels: quiet) == -80)
    }

    @Test func sustainedPeakIgnoresSoundShorterThanSpeech() {
        #expect(trimmer.sustainedPeak(ofFrameLevels: [-70, -5, -70, -30, -25, -28, -70]) == -30)
        #expect(trimmer.sustainedPeak(ofFrameLevels: [-5, -5]) == AudioLevel.silenceDecibels)
    }

    @Test func softWordEndingsAreKeptOnceSpeechIsFound() throws {
        // A loud second followed by a tail 20 dB quieter, over a -60 dBFS noise floor.
        let voiced =
            Signal.speech(amplitude: 0.3, duration: 1, sampleRate: rate)
            + Signal.speech(amplitude: 0.03, duration: 0.5, sampleRate: rate)
        let speech =
            Signal.silence(duration: 1, sampleRate: rate) + voiced + Signal.silence(duration: 1, sampleRate: rate)
        let samples = Signal.mix(speech, Signal.noise(amplitude: 0.0017, duration: 3.5, sampleRate: rate))
        let (_, end) = seconds(try #require(trimmer.speechRange(in: samples, sampleRate: rate)))
        #expect(end >= 2.5)
    }

    @Test func soundCutOffByTheEndOfTheRecordingMustStillLastLongEnough() {
        let quiet = Signal.silence(duration: 1, sampleRate: 16_000)
        let burst = Signal.sine(frequency: 300, duration: 0.041, sampleRate: 16_000)
        #expect(EdgeTrimmer().speechRange(in: quiet + burst, sampleRate: 16_000) == nil)
        #expect(EdgeTrimmer().frameLevels(of: quiet + burst, sampleRate: 16_000).count == 52)
    }

    @Test func speechRunningToTheEndKeepsTheSamplesAfterTheLastWholeFrame() throws {
        let quiet = Signal.silence(duration: 1, sampleRate: 16_000)
        let samples = quiet + Signal.speech(duration: 0.5, sampleRate: 16_000) + [0.2, 0.2, 0.2]
        let range = try #require(EdgeTrimmer(padding: 0).speechRange(in: samples, sampleRate: 16_000))
        #expect(range.upperBound == samples.count)
    }
}

import Testing

@testable import ReechoCore

@Suite struct ResamplerTests {
    /// Largest difference between `output` and an ideal sine, ignoring the filter's settling time at each end.
    private func maxError(_ output: [Float], frequency: Double, amplitude: Float, sampleRate: Double) -> Float {
        let ideal = Signal.sine(
            frequency: frequency, amplitude: amplitude, duration: Double(output.count) / sampleRate,
            sampleRate: sampleRate)
        let margin = Int(0.01 * sampleRate)
        return zip(output, ideal).dropFirst(margin).dropLast(margin).map { abs($0 - $1) }.max() ?? .infinity
    }

    @Test func downmixAveragesChannels() {
        #expect(Resampler.downmix(interleaved: [1, 0, 0.5, 0.5, -1, 1], channels: 2) == [0.5, 0.5, 0])
        #expect(Resampler.downmix(interleaved: [0.3, 0.6, 0.9], channels: 3).count == 1)
    }

    @Test func downmixPassesMonoThroughAndDropsPartialFrames() {
        #expect(Resampler.downmix(interleaved: [0.1, 0.2], channels: 1) == [0.1, 0.2])
        #expect(Resampler.downmix(interleaved: [0.1, 0.2], channels: 0) == [0.1, 0.2])
        #expect(Resampler.downmix(interleaved: [1, 1, 1], channels: 2) == [1])
    }

    @Test func equalOrInvalidRatesReturnInputUnchanged() {
        let input: [Float] = [0.1, 0.2, 0.3]
        #expect(Resampler.resample(input, from: 16_000, to: 16_000) == input)
        #expect(Resampler.resample(input, from: 0, to: 16_000) == input)
        #expect(Resampler.resample(input, from: 48_000, to: -1) == input)
        #expect(Resampler.resample([], from: 48_000, to: 16_000).isEmpty)
    }

    @Test(arguments: [48_000.0, 44_100, 32_000, 22_050, 8_000, 96_000])
    func convertsToEngineRatePreservingToneAndLength(sourceRate: Double) {
        let input = Signal.sine(frequency: 1_000, amplitude: 0.5, duration: 1, sampleRate: sourceRate)
        let output = Resampler.resample(input, from: sourceRate, to: 16_000)
        #expect(output.count == 16_000)
        #expect(maxError(output, frequency: 1_000, amplitude: 0.5, sampleRate: 16_000) < 0.005)
    }

    @Test func ratesWithoutASmallRatioUseTheDirectPath() {
        #expect(Resampler.phaseCount(sourceRate: 44_100.5, targetRate: 16_000) == nil)
        #expect(Resampler.phaseCount(sourceRate: 44_101, targetRate: 16_000) == nil)
        #expect(Resampler.phaseCount(sourceRate: 48_000, targetRate: 16_000) == 1)
        #expect(Resampler.phaseCount(sourceRate: 44_100, targetRate: 16_000) == 160)
        let input = Signal.sine(frequency: 1_000, amplitude: 0.5, duration: 0.25, sampleRate: 44_101)
        let output = Resampler.resample(input, from: 44_101, to: 16_000)
        #expect(output.count == 4_000)
        #expect(maxError(output, frequency: 1_000, amplitude: 0.5, sampleRate: 16_000) < 0.005)
    }

    @Test func downsamplingRemovesContentAboveTheNewNyquist() {
        // 10 kHz cannot be represented at 16 kHz; unfiltered it would alias to 6 kHz at full level.
        let input = Signal.sine(frequency: 10_000, amplitude: 0.5, duration: 0.5, sampleRate: 48_000)
        let output = Resampler.resample(input, from: 48_000, to: 16_000)
        // The first and last 10 ms are excluded: the filter is still settling there.
        #expect(AudioLevel(samples: output.dropFirst(160).dropLast(160)).rmsDecibels < -60)
    }

    @Test func preservesConstantLevelAwayFromTheEdges() {
        let output = Resampler.resample([Float](repeating: 0.25, count: 4_800), from: 48_000, to: 16_000)
        #expect(output[200..<1_400].allSatisfy { abs($0 - 0.25) < 1e-4 })
    }

    @Test func shortInputsDoNotCrash() {
        #expect(Resampler.resample([0.5], from: 48_000, to: 16_000).isEmpty)
        #expect(Resampler.resample([0.5, 0.5], from: 8_000, to: 16_000).count == 4)
        #expect(Resampler.resample([0.5, 0.5, 0.5], from: 48_000, to: 16_000, zeroCrossings: 0).count == 1)
    }
}

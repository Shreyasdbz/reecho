import Testing

@testable import ReechoCore

@Suite struct AudioLevelTests {
    @Test func emptyBlockIsSilent() {
        let level = AudioLevel(samples: [Float]())
        #expect(level.rms == 0)
        #expect(level.peak == 0)
        #expect(level.rmsDecibels == AudioLevel.silenceDecibels)
        #expect(level.normalized() == 0)
    }

    @Test func sineHasExpectedRMSAndPeak() {
        let level = AudioLevel(samples: Signal.sine(frequency: 440, amplitude: 0.5, duration: 1, sampleRate: 16_000))
        #expect(abs(level.rms - 0.353_553_4) < 1e-3)
        #expect(abs(level.peak - 0.5) < 1e-3)
        #expect(abs(level.peakDecibels - (-6.02)) < 0.05)
        #expect(abs(level.rmsDecibels - (-9.03)) < 0.05)
    }

    @Test func negativeSamplesCountTowardsPeak() {
        #expect(AudioLevel(samples: [0.1, -0.8, 0.2]).peak == 0.8)
    }

    @Test func normalizedMapsDecibelsOntoUnitRange() {
        #expect(AudioLevel(rms: 1, peak: 1).normalized() == 1)
        #expect(AudioLevel(rms: 2, peak: 2).normalized() == 1)
        #expect(abs(AudioLevel(rms: 0.001, peak: 0.001).normalized(floor: -60)) < 1e-5)
        #expect(abs(AudioLevel(rms: 0.0316, peak: 0.0316).normalized(floor: -60) - 0.5) < 0.01)
        #expect(AudioLevel(rms: 0.00001, peak: 0.00001).normalized(floor: -60) == 0)
        #expect(AudioLevel(rms: 0.5, peak: 0.5).normalized(floor: 0) == 1)
        #expect(AudioLevel(rms: 0, peak: 0).normalized(floor: 0) == 0)
    }

    @Test func meterRisesFasterThanItFalls() {
        var meter = LevelMeter(attack: 0.5, release: 0.1)
        let loud = AudioLevel(rms: 1, peak: 1)
        let quiet = AudioLevel(rms: 0, peak: 0)
        #expect(meter.update(with: loud) == 0.5)
        #expect(meter.update(with: loud) == 0.75)
        let afterRelease = meter.update(with: quiet)
        #expect(abs(afterRelease - 0.675) < 1e-6)
        #expect(meter.value == afterRelease)
        meter.reset()
        #expect(meter.value == 0)
    }
}

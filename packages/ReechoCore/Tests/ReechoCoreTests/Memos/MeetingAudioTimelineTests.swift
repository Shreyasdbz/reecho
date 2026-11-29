// Exercise alignment, bounded gaps, delayed inputs and clipping in live call recordings.
import Foundation
import ReechoCore
import Testing

@Test func quietMicrophoneIsNotBuriedByCallAudio() throws {
    let rate = MeetingAudioTimeline.rate
    let count = rate * 3
    let microphone = studioTone(hz: 431, peak: 0.004, frames: count, rate: rate)
    let application = studioTone(hz: 733, peak: 0.12, frames: count, rate: rate)
    var mix = MeetingAudioTimeline()
    var output: [Float] = []
    for start in stride(from: 0, to: count, by: 320) {
        output += try mix.add(Array(microphone[start..<start + 320]), at: start, from: .microphone)
        output += try mix.add(Array(application[start..<start + 320]), at: start, from: .application)
    }
    output += mix.finish()
    #expect(output.count == count)
    let settled = (count - rate)..<count
    let localPeak = tonePeak(in: output[settled], hz: 431, rate: rate)
    let appPeak = tonePeak(in: output[settled], hz: 733, rate: rate)
    #expect(localPeak > 0.05)
    #expect(abs(appPeak - 0.12) < 0.0001)
    #expect(AudioLevel(samples: output).peak < 1)
    reportToneLevels("overlapping call microphone", before: 0.004 * 0.65, after: localPeak)
    reportToneLevels("overlapping call application", before: 0.12 * 0.65, after: appPeak)
}

@Test func studioLevelingKeepsAudibleOnsetsNearSettledLevel() throws {
    let rate = MeetingAudioTimeline.rate
    let tone = studioTone(hz: 733, peak: 0.12, frames: rate, rate: rate)
    let silence = Array(repeating: Float(0), count: rate / 2)
    var live = StudioRecordingLevel(rate: Double(rate))
    #expect(live.microphoneSamples(silence) == silence)
    let preview = live.microphoneSamples(tone)

    var mix = MeetingAudioTimeline()
    var call = try mix.add(tone, at: silence.count, from: .application)
    call += mix.finish()
    #expect(call.prefix(silence.count).elementsEqual(silence))
    #expect(call.dropFirst(silence.count).elementsEqual(preview))

    let initial = AudioLevel(samples: preview.prefix(rate / 100))
    let settled = AudioLevel(samples: preview.suffix(rate / 100))
    let input = AudioLevel(samples: tone.prefix(rate / 100))
    #expect(abs(initial.peak - input.peak) < 0.001)
    #expect(abs(initial.peak - settled.peak) < 0.001)
    print(
        String(
            format: "Studio onset peak (first 10 ms, raw -> leveled): %.2f -> %.2f dBFS",
            input.peakDecibels, initial.peakDecibels))
}

@Test func callLevelingDoesNotRaiseVeryLowNoiseOrFillGaps() throws {
    var mix = MeetingAudioTimeline()
    let quiet = Array(repeating: Float(0.0003), count: 1_600)
    #expect(try mix.add(quiet, at: 1_000, from: .microphone).isEmpty)
    #expect(try mix.add([.nan], at: 2_700, from: .application).isEmpty)
    let output = mix.finish()
    #expect(output == Array(repeating: 0, count: 1_000) + quiet + Array(repeating: 0, count: 101))
}

@Test func callSourcesAlignAcrossPacketBoundaries() throws {
    var mix = MeetingAudioTimeline()
    #expect(try mix.add([1, 1, 1], at: 1, from: .application).isEmpty)
    #expect(try mix.add([-1, -1], at: 2, from: .microphone).isEmpty)
    #expect(try mix.add([1, 1], at: 3, from: .application).isEmpty)
    #expect(try mix.add([1], at: 1, from: .application).isEmpty)
    #expect(mix.finish() == [0, 0.95, 0, 0, 0.95])
    #expect(mix.finish().isEmpty)
}

@Test func callTimelineFlushesLateSamplesOnlyOnce() throws {
    var mix = MeetingAudioTimeline()
    let half = MeetingAudioTimeline.rate / 2
    let first = try mix.add(Array(repeating: 1, count: half + 2), at: 0, from: .microphone)
    #expect(first == [0.95, 0.95])
    #expect(try mix.add([1, 1, 1], at: 0, from: .application).isEmpty)
    let tail = mix.finish()
    #expect(tail.count == half)
    #expect(tail[0] > tail[1] && tail[0] < 1 && tail[1] == 0.95)
}

@Test func callTimelineRejectsOversizedPacketsAndTimeJumps() throws {
    var mix = MeetingAudioTimeline()
    #expect(try mix.add([], at: 0, from: .microphone).isEmpty)
    #expect(throws: MeetingAudioTimeline.TimelineError.self) { try mix.add([1], at: Int.max, from: .application) }
    #expect(throws: MeetingAudioTimeline.TimelineError.self) {
        try mix.add(Array(repeating: 1, count: MeetingAudioTimeline.rate * 5 + 1), at: 0, from: .microphone)
    }
    #expect(mix.finish().isEmpty)
}

func studioTone(hz: Int, peak: Float, frames: Int, rate: Int) -> [Float] {
    (0..<frames).map { peak * Float(sin(2 * .pi * Double(hz * $0) / Double(rate))) }
}

private func tonePeak(in samples: ArraySlice<Float>, hz: Int, rate: Int) -> Float {
    let basis = studioTone(hz: hz, peak: 1, frames: samples.count, rate: rate)
    return abs(zip(samples, basis).reduce(0) { $0 + $1.0 * $1.1 }) * 2 / Float(samples.count)
}

func reportToneLevels(_ label: String, before: Float, after: Float) {
    func decibels(_ peak: Float) -> String {
        String(
            format: "%.2f RMS / %.2f peak dBFS", AudioLevel.decibels(peak / (Float(2).squareRoot())),
            AudioLevel.decibels(peak))
    }
    print("Studio levels (\(label)): \(decibels(before)) -> \(decibels(after))")
}

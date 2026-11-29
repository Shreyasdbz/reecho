// Exercise alignment, bounded gaps, delayed inputs and clipping in live call recordings.
import ReechoCore
import Testing

@Test func callSourcesAlignAcrossPacketBoundaries() throws {
    var mix = MeetingAudioTimeline()
    #expect(try mix.add([1, 1, 1], at: 1, from: .application).isEmpty)
    #expect(try mix.add([-1, -1], at: 2, from: .microphone).isEmpty)
    #expect(try mix.add([1, 1], at: 3, from: .application).isEmpty)
    #expect(try mix.add([1], at: 1, from: .application).isEmpty)
    #expect(mix.finish() == [0, 0.65, 0, 0, 0.65])
    #expect(mix.finish().isEmpty)
}

@Test func callTimelineFlushesLateSamplesOnlyOnce() throws {
    var mix = MeetingAudioTimeline()
    let half = MeetingAudioTimeline.rate / 2
    let first = try mix.add(Array(repeating: 1, count: half + 2), at: 0, from: .microphone)
    #expect(first == [0.65, 0.65])
    #expect(try mix.add([1, 1, 1], at: 0, from: .application).isEmpty)
    let tail = mix.finish()
    #expect(tail.count == half)
    #expect(tail[0] == 1 && tail[1] == 0.65)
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

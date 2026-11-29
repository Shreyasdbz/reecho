// Pins the distinction between a brief reply and an unsupported overlapping speaker ID.
import ReechoCore
import Testing

@Test func supportedTurnsKeepBriefRepliesAndRepeatedOverlaps() {
    let turns = [
        MeetingTurn(speaker: 8, start: 0, end: 4),
        MeetingTurn(speaker: 5, start: 0, end: 0.8),
        MeetingTurn(speaker: 3, start: 1, end: 1.3),
        MeetingTurn(speaker: 3, start: 2, end: 2.7),
        MeetingTurn(speaker: 9, start: 3.9, end: 4.3),
    ]
    #expect(
        MeetingTurn.supportedEstimates(turns.reversed()) == [
            MeetingTurn(speaker: 1, start: 0, end: 4),
            MeetingTurn(speaker: 2, start: 1, end: 1.3),
            MeetingTurn(speaker: 2, start: 2, end: 2.7),
            MeetingTurn(speaker: 3, start: 3.9, end: 4.3),
        ])
}

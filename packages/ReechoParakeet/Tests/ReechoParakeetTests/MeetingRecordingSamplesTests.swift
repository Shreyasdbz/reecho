// Exercises the padded and out-of-order audio requests made by the offline speaker models.
import AVFoundation
import Foundation
import Testing

@testable import ReechoParakeet

@Test func speakerWindowsReadTheRequestedFramesAndStopAfterCancellation() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 2))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4))
    buffer.frameLength = 4
    let channels = try #require(buffer.floatChannelData)
    for index in 0..<4 {
        channels[0][index] = Float(index) / 4
        channels[1][index] = 0
    }
    try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
    let reader = try MeetingRecordingSamples(url)
    func read(_ offset: Int) throws -> [Float] {
        var output = [Float](repeating: -1, count: 4)
        try reader.copySamples(into: &output, offset: offset, count: output.count)
        return output
    }
    #expect(try read(2) == [0.25, 0.375, 0, 0])
    #expect(try read(0) == [0, 0.125, 0.25, 0.375])
    #expect(try read(6) == [0, 0, 0, 0])
    reader.cancel()
    #expect(throws: CancellationError.self) { try read(0) }
}

@Test func speakerWindowSpansMultipleCoreAudioReads() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 192_000))
    buffer.frameLength = buffer.frameCapacity
    let channel = try #require(buffer.floatChannelData)[0]
    for index in 0..<Int(buffer.frameLength) { channel[index] = Float(index) / 200_000 }
    try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
    let reader = try MeetingRecordingSamples(url)
    var window = [Float](repeating: -1, count: 160_000)
    try reader.copySamples(into: &window, offset: 16_000, count: window.count)
    #expect(window.first == channel[16_000])
    #expect(window.last == channel[175_999])
}

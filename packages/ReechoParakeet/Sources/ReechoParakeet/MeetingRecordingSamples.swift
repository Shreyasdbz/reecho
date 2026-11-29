// Gives the offline segmenter and embedding extractor cancellable reads on the same open recording.
import AVFoundation
import FluidAudio
import Foundation
import ReechoCore

final class MeetingRecordingSamples: AudioSampleSource, @unchecked Sendable {
    let sampleCount: Int
    private let file: AVAudioFile
    private let lock = NSLock()
    private var cancelled = false

    init(_ url: URL) throws {
        file = try AVAudioFile(forReading: url)
        guard file.processingFormat.sampleRate == 16_000 else { throw MemoError.invalidAudio }
        sampleCount = Int(file.length)
    }

    func cancel() {
        lock.withLock { cancelled = true }
    }

    func copySamples(into destination: UnsafeMutablePointer<Float>, offset: Int, count: Int) throws {
        try lock.withLock {
            guard !cancelled else { throw CancellationError() }
            guard count > 0 else { return }
            guard offset >= 0 else { throw MemoError.invalidAudio }
            let available = min(count, max(0, sampleCount - offset))
            if available < count {
                destination.advanced(by: available).update(repeating: 0, count: count - available)
            }
            guard available > 0 else { return }
            guard let capacity = AVAudioFrameCount(exactly: available),
                let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: capacity)
            else { throw MemoError.invalidAudio }
            file.framePosition = AVAudioFramePosition(offset)
            var copied = 0
            while copied < available {
                try file.read(into: buffer, frameCount: AVAudioFrameCount(available - copied))
                let frames = Int(buffer.frameLength)
                guard frames > 0, let channels = buffer.floatChannelData else { throw MemoError.invalidAudio }
                let output = destination.advanced(by: copied)
                if buffer.format.channelCount == 1 {
                    output.update(from: channels[0], count: frames)
                } else {
                    PCMBuffer.monoSamples(buffer).withUnsafeBufferPointer {
                        if let base = $0.baseAddress { output.update(from: base, count: frames) }
                    }
                }
                copied += frames
            }
        }
    }
}

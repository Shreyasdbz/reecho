// Writes mono PCM packets to Studio's private draft on the capture queue.
import AVFoundation
import ReechoCore

struct StudioAudioFile {
    let format: AVAudioFormat
    private let file: AVAudioFile

    init(at url: URL, pcm16: Bool = false) throws {
        guard
            let mono = AVAudioFormat(
                standardFormatWithSampleRate: Double(StudioLiveTranscription.sampleRate), channels: 1)
        else { throw MemoError.invalidAudio }
        format = mono
        var settings = mono.settings
        if pcm16 {
            settings[AVLinearPCMIsFloatKey] = false
            settings[AVLinearPCMBitDepthKey] = 16
        }
        file = try AVAudioFile(forWriting: url, settings: settings)
    }

    func write(_ samples: [Float]) throws {
        guard !samples.isEmpty else { return }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: UInt32(samples.count)),
            let dest = buffer.floatChannelData?[0]
        else { throw MemoError.invalidAudio }
        buffer.frameLength = buffer.frameCapacity
        samples.withUnsafeBufferPointer { source in
            if let base = source.baseAddress { dest.update(from: base, count: source.count) }
        }
        try file.write(from: buffer)
    }
}

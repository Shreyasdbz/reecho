// Reads a voice memo in bounded windows and feeds the same local pipeline used by dictation.

#if os(macOS)
    import AVFoundation
    import Foundation

    /// Audio sample ranges, in seconds from the original recording, with their recognized passage.
    public struct MemoPassage: Codable, Equatable, Sendable {
        public let start: Double
        public let end: Double
        public let text: String

        public func contains(_ position: TimeInterval) -> Bool { start <= position && position < end }
    }

    /// Long memos are read in windows, with the read boundary moved back into a pause when available.
    public struct MemoTranscription: Sendable {
        private let transcriber: any DictationTranscribing
        private let windowSeconds: Double

        public init(transcriber: any DictationTranscribing) {
            self.init(transcriber: transcriber, windowSeconds: 8)
        }

        init(transcriber: any DictationTranscribing, windowSeconds: Double) {
            self.transcriber = transcriber
            self.windowSeconds = windowSeconds
        }

        /// Returns the complete text only after every window succeeds, so an interrupted run can be retried.
        public func run(entry: MemoEntry, store: MemoStore) async throws -> String {
            try await passages(entry: entry, store: store).map(\.text).joined(separator: " ")
        }

        public func passages(entry: MemoEntry, store: MemoStore) async throws -> [MemoPassage] {
            let reader = try store.readAudio(entry) { try AVAudioFile(forReading: $0) }
            let rate = reader.processingFormat.sampleRate
            guard rate > 0, rate <= 192_000, (1...2).contains(reader.processingFormat.channelCount), reader.length > 0
            else {
                throw MemoError.invalidAudio
            }
            let limit = min(1_920_000, Int(windowSeconds * rate))
            guard limit > 0,
                let buffer = AVAudioPCMBuffer(
                    pcmFormat: reader.processingFormat, frameCapacity: AVAudioFrameCount(limit + 1))
            else { throw MemoError.invalidAudio }
            let segmenter = SpeechSegmenter(maximumDuration: Double(limit) / rate, searchFraction: 0.45)
            var phrases: [MemoPassage] = []
            while reader.framePosition < reader.length {
                try Task.checkCancellation()
                let start = reader.framePosition
                try reader.read(
                    into: buffer, frameCount: AVAudioFrameCount(min(reader.length - start, Int64(limit + 1))))
                let samples = PCMBuffer.monoSamples(buffer)
                guard let first = segmenter.segments(of: samples, sampleRate: rate).first else {
                    throw MemoError.invalidAudio
                }
                if first.count < samples.count { reader.framePosition = start + Int64(first.count) }
                let payload = PipelinePayload(samples: Array(samples[first]), sampleRate: rate)
                let text = try await transcriber.transcribe(payload).trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    let voiced = EdgeTrimmer().speechRange(in: payload.samples, sampleRate: rate) ?? 0..<first.count
                    phrases.append(
                        MemoPassage(
                            start: (Double(start) + Double(voiced.lowerBound)) / rate,
                            end: (Double(start) + Double(voiced.upperBound)) / rate, text: text))
                }
            }
            try Task.checkCancellation()
            return phrases
        }
    }
#endif

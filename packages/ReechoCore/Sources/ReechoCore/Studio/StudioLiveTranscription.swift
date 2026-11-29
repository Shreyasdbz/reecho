// Bounds and transcribes Studio's in-memory preview independently of the saved recording.
import Foundation

/// A provisional decode and the audio position of the last speech in its chunk.
public struct StudioLiveUpdate: Sendable {
    public let text: String
    public let speechEndFrame: Int
}

/// A bounded, single-consumer input for provisional Studio transcription.
public final class StudioLiveTranscription: @unchecked Sendable {
    /// Preview packets use the same 16 kHz mono format as the Studio call timeline.
    public static let sampleRate = MeetingAudioTimeline.rate
    private let chunks: AsyncStream<StudioLiveChunker.Chunk>
    private let continuation: AsyncStream<StudioLiveChunker.Chunk>.Continuation
    private let lock = NSLock()
    private var chunker = StudioLiveChunker()
    private var closed = false

    public init() {
        (chunks, continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(2))
    }

    /// Append samples in capture order. This never waits for the model.
    public func append(_ samples: [Float]) {
        lock.withLock {
            guard !closed else { return }
            chunker.append(samples) { continuation.yield($0) }
        }
    }

    /// Stop accepting audio. The final recording pass owns any unfinished chunk.
    public func finish() {
        lock.withLock {
            closed = true
            continuation.finish()
        }
    }

    /// Decode serially until finished or cancelled; each nonempty result is delivered once, in order.
    public func run(
        transcriber: any DictationTranscribing, onUpdate: @Sendable (StudioLiveUpdate) async -> Void
    ) async throws {
        try Task.checkCancellation()
        for await chunk in chunks {
            try Task.checkCancellation()
            var payload = PipelinePayload(samples: chunk.samples, sampleRate: Double(Self.sampleRate))
            payload.hasVerifiedSpeechBounds = chunk.hasVerifiedSpeechBounds
            let text = try await transcriber.transcribe(payload).trimmingCharacters(in: .whitespacesAndNewlines)
            try Task.checkCancellation()
            if !text.isEmpty { await onUpdate(StudioLiveUpdate(text: text, speechEndFrame: chunk.speechEndFrame)) }
        }
        try Task.checkCancellation()
    }
}

struct StudioLiveChunker {
    struct Chunk: Sendable {
        let samples: [Float]
        let speechEndFrame: Int
        let hasVerifiedSpeechBounds: Bool
    }

    private let rate = StudioLiveTranscription.sampleRate
    private let vad = EdgeTrimmer(padding: 0.12)
    private let segmenter = SpeechSegmenter(maximumDuration: 5, searchFraction: 0.25)
    private var pending: [Float] = []
    private var startFrame = 0
    private var untilProbe = StudioLiveTranscription.sampleRate / 8

    mutating func append(_ samples: [Float], emit: (Chunk) -> Void) {
        var cursor = 0
        while cursor < samples.count {
            let count = min(untilProbe, samples.count - cursor)
            pending.append(contentsOf: samples[cursor..<cursor + count])
            cursor += count
            untilProbe -= count
            if untilProbe == 0 {
                untilProbe = rate / 8
                if let chunk = probe() { emit(chunk) }
            }
        }
    }

    private mutating func probe() -> Chunk? {
        guard let speech = vad.speechRange(in: pending, sampleRate: Double(rate)) else {
            if pending.count > rate * 5 { consume(pending.count - rate) }
            return nil
        }
        let silence = pending.count - speech.upperBound
        if pending.count >= rate && silence >= rate / 4 {
            let chunk = Chunk(
                samples: Array(pending[speech]),
                speechEndFrame: startFrame + speech.upperBound - Int(vad.padding * Double(rate)),
                hasVerifiedSpeechBounds: true)
            consume(speech.upperBound)
            return chunk
        }
        if pending.count > rate * 5,
            let first = segmenter.segments(of: pending, sampleRate: Double(rate)).first
        {
            let chunk = Chunk(
                samples: Array(pending[first]), speechEndFrame: startFrame + first.upperBound,
                hasVerifiedSpeechBounds: false)
            consume(first.upperBound)
            return chunk
        }
        return nil
    }

    private mutating func consume(_ count: Int) {
        pending.removeFirst(count)
        startFrame += count
    }
}

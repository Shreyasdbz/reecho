// Exercises preview segmentation, overload and cancellation without capture hardware or a speech model.
import Testing

@testable import ReechoCore

private let rate = StudioLiveTranscription.sampleRate
private let phrase = Array(repeating: Float(0.1), count: rate)
private let pause = Array(repeating: Float(0), count: rate / 2)

@Test func studioPreviewWaitsForPauseAndKeepsAbsoluteOffsets() {
    var chunker = StudioLiveChunker()
    var chunks: [StudioLiveChunker.Chunk] = []
    chunker.append(Array(repeating: 0, count: rate * 20)) { chunks.append($0) }
    chunker.append(phrase) { chunks.append($0) }
    #expect(chunks.isEmpty)
    chunker.append(pause + phrase + pause) { chunks.append($0) }
    #expect(chunks.map(\.speechEndFrame) == [rate * 21, rate * 22 + rate / 2])
    #expect(chunks.allSatisfy { $0.samples.filter { $0 == 0.1 }.count == rate })
}

@Test func studioPreviewBoundsChunksDuringUnbrokenSpeech() {
    var chunker = StudioLiveChunker()
    var chunks: [StudioLiveChunker.Chunk] = []
    chunker.append(Array(repeating: Float(0.1), count: rate * 12)) { chunks.append($0) }
    #expect(chunks.count == 2)
    var end = 0
    for chunk in chunks {
        #expect(chunk.samples.count <= rate * 5)
        #expect(chunk.speechEndFrame == end + chunk.samples.count)
        end = chunk.speechEndFrame
    }
}

@Test func studioPreviewDeliversQuietSpeechToTheRecognitionEngine() async throws {
    let quietSpeech = Array(repeating: Float(0.004), count: rate * 3)
    let recording = pause + quietSpeech + pause
    var chunker = StudioLiveChunker()
    var chunks: [StudioLiveChunker.Chunk] = []
    chunker.append(recording) { chunks.append($0) }
    try #require(chunks.count == 1)
    let withoutContext = PipelinePayload(samples: chunks[0].samples, sampleRate: Double(rate))
    #expect(try await EdgeTrimStage().process(withoutContext).samples.isEmpty)

    let live = StudioLiveTranscription()
    live.append(recording)
    live.finish()
    let engine = PreviewRecognitionEngine()
    let transcriber = ProfileTranscriber(engine: { engine })
    let updates = PreviewUpdates()

    try await live.run(transcriber: transcriber) { await updates.append($0) }

    let decoded = await engine.decoded
    #expect(decoded.count == 1)
    #expect(decoded.first?.filter { $0 == 0.004 }.count == quietSpeech.count)
    #expect(await updates.offsets == [rate * 3 + pause.count])
}

@Test func studioPreviewDropsOldQueuedChunksAndNeverPublishesAfterCancellation() async throws {
    let live = StudioLiveTranscription()
    for _ in 0..<5 { live.append(phrase + pause) }
    live.finish()
    live.append(phrase + pause)
    let updates = PreviewUpdates()
    try await live.run(transcriber: PreviewDecoder()) { await updates.append($0) }
    #expect(await updates.offsets == [rate * 5 + rate / 2, rate * 7])

    let cancelled = StudioLiveTranscription()
    cancelled.append(phrase + pause)
    let (started, signal) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let decoder = PausedPreviewDecoder(started: signal)
    let task = Task {
        try await cancelled.run(transcriber: decoder) { await updates.append($0) }
    }
    var events = started.makeAsyncIterator()
    await events.next()
    task.cancel()
    cancelled.finish()
    await decoder.release()
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(await updates.offsets.count == 2)
}

private struct PreviewDecoder: DictationTranscribing {
    func transcribe(_ recording: PipelinePayload) async throws -> String {
        "Preview"
    }
}

private actor PreviewRecognitionEngine: SpeechEngine {
    let id = "preview-test"
    let sampleRate = Double(rate)
    private(set) var decoded: [[Float]] = []

    func prepare() async throws {}

    func transcribe(_ samples: [Float]) async throws -> String {
        decoded.append(samples)
        return "Quiet passage"
    }
}

private actor PausedPreviewDecoder: DictationTranscribing {
    let started: AsyncStream<Void>.Continuation
    private var decoding: CheckedContinuation<Void, Never>?

    init(started: AsyncStream<Void>.Continuation) { self.started = started }

    func transcribe(_ recording: PipelinePayload) async throws -> String {
        await withCheckedContinuation {
            decoding = $0
            started.yield(())
        }
        return "Late preview"
    }

    func release() {
        decoding?.resume()
        decoding = nil
    }
}

private actor PreviewUpdates {
    var offsets: [Int] = []
    func append(_ update: StudioLiveUpdate) { offsets.append(update.speechEndFrame) }
}

// Pace file audio through Studio's preview and measure local latency and process CPU.
import Foundation
import ReechoCore
import ReechoEvals

private struct StudioLiveResult: Encodable {
    let audioSeconds: Double
    let elapsedSeconds: Double
    let cpuPercentOfOneCore: Double
    let firstTextMilliseconds: Double?
    let endOfChunkToText: LatencyStats?
    let provisionalText: [String]
}

private actor StudioLiveProbe {
    let start: ContinuousClock.Instant
    var updates: [(elapsed: Double, lag: Double, text: String)] = []

    init(start: ContinuousClock.Instant) { self.start = start }

    func append(_ update: StudioLiveUpdate) {
        let elapsed = milliseconds(start.duration(to: ContinuousClock().now))
        let captured = Double(update.speechEndFrame) / Double(StudioLiveTranscription.sampleRate) * 1_000
        updates.append((elapsed, max(0, elapsed - captured), update.text))
    }
}

func runStudioLive(_ options: Options) async throws {
    let fixture = try PCMBuffer.load(contentsOf: options.url("audio"))
    guard !fixture.samples.isEmpty else { throw UsageError(description: "audio fixture is empty") }
    let rate = StudioLiveTranscription.sampleRate
    let samples = Resampler.resample(fixture.samples, from: fixture.sampleRate, to: Double(rate))
    let engine = makeEngine()
    try await engine.prepare()
    let transcriber = try PipelineTranscriber(engine: engine)
    let input = StudioLiveTranscription()
    let clock = ContinuousClock()
    let before = try usage(of: getpid())
    let start = clock.now
    let probe = StudioLiveProbe(start: start)
    let worker = Task { try await input.run(transcriber: transcriber) { await probe.append($0) } }
    defer {
        input.finish()
        worker.cancel()
    }
    var level = StudioRecordingLevel(rate: Double(rate))
    let padded = samples + Array(repeating: Float(0), count: rate / 2)
    for frame in stride(from: 0, to: padded.count, by: rate / 50) {
        let end = min(padded.count, frame + rate / 50)
        try await clock.sleep(until: start + .seconds(Double(end) / Double(rate)))
        input.append(level.microphoneSamples(Array(padded[frame..<end])))
    }
    input.finish()
    try await worker.value
    let elapsed = milliseconds(start.duration(to: clock.now)) / 1_000
    let after = try usage(of: getpid())
    let updates = await probe.updates
    try printJSON(
        StudioLiveResult(
            audioSeconds: Double(samples.count) / Double(rate), elapsedSeconds: elapsed,
            cpuPercentOfOneCore: (after.cpuSeconds - before.cpuSeconds) / elapsed * 100,
            firstTextMilliseconds: updates.first?.elapsed, endOfChunkToText: LatencyStats(updates.map(\.lag)),
            provisionalText: updates.map(\.text)))
}

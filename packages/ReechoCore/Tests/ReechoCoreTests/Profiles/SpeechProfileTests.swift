// Exercises transactional model selection, persistence and per-recording snapshots without model weights.

import Foundation
import Testing

@testable import ReechoCore

private struct TestEngine: SpeechEngine {
    let id: String
    let sampleRate = 16_000.0
    let maximumDuration: Double? = 0.4
    var onPrepare: @Sendable () async throws -> Void = {}
    var onTranscribe: @Sendable () async -> Void = {}

    func prepare() async throws { try await onPrepare() }
    func transcribe(_ samples: [Float]) async throws -> String {
        await onTranscribe()
        return id
    }
}

@MainActor @Suite struct SpeechProfileTests {
    @Test func highFrequencyDownloadsPublishOnlyVisibleProgressChanges() {
        let meter = ModelProgressMeter()
        func update(_ bytes: Int64, phase: ModelInstallProgress.Phase = .downloading) -> Bool {
            meter.shouldPublish(.init(phase: phase, completedByteCount: bytes, totalByteCount: 1_000))
        }
        #expect(update(0))
        #expect(!update(1))
        #expect(!update(9))
        #expect(update(10))
        #expect(update(10, phase: .verifying))
        #expect(update(1_000, phase: .verifying))
    }

    @Test func legacyAndUnknownSelectionsUseBalanced() {
        #expect(SpeechProfile(storedValue: nil) == .balanced)
        #expect(SpeechProfile(storedValue: "future") == .balanced)
        for profile in SpeechProfile.allCases {
            #expect(SpeechProfile(storedValue: profile.rawValue) == profile)
            #expect(!profile.title.isEmpty)
        }
    }

    @Test func failedSwitchLeavesPreparedEngineAndPreferencesIntact() async {
        let failure = ModelStoreError.downloadFailed(file: "weights.bin", reason: "offline")
        var persisted: [SpeechProfile] = []
        var factories = 0
        let runtime = SpeechProfileRuntime(active: .balanced) { profile, _ in
            factories += 1
            return TestEngine(
                id: profile.rawValue,
                onPrepare: {
                    if profile == .accurate { throw failure }
                })
        } persist: {
            persisted.append($0)
        }
        #expect(runtime.engine.id == "balanced")
        await runtime.prepare(.balanced)
        await runtime.prepare(.balanced)
        #expect(factories == 1)
        await runtime.prepare(.accurate)
        #expect(runtime.switchError?.message == failure.message)
        #expect(runtime.engine.id == "balanced")
        #expect(runtime.status == .ready)
        #expect(runtime.preparing == nil)
        #expect(persisted.isEmpty)
        await runtime.prepare(.fast)
        #expect(runtime.switchError == nil)
        #expect(runtime.engine.id == "fast")
        #expect(persisted == [.fast])
    }

    @Test func preparingNewWeightsKeepsOldEngineAvailableAndIgnoresConcurrentSelection() async {
        let (events, started) = AsyncStream.makeStream(of: Void.self)
        let (ready, finish) = AsyncStream.makeStream(of: Void.self)
        let progress = ModelInstallProgress(phase: .downloading, completedByteCount: 1, totalByteCount: 2)
        let runtime = SpeechProfileRuntime(active: .balanced) { profile, notify in
            TestEngine(
                id: profile.rawValue,
                onPrepare: {
                    if profile == .accurate {
                        notify(progress)
                        started.yield()
                        for await _ in ready { break }
                    }
                })
        } persist: { _ in
        }
        await runtime.prepare(.balanced)
        let pending = Task { await runtime.prepare(.accurate) }
        for await _ in events { break }
        while runtime.progress == nil { await Task.yield() }
        #expect(runtime.progress == progress)
        #expect(runtime.engine.id == "balanced")
        #expect(runtime.status == .ready)
        await runtime.prepare(.fast)
        #expect(runtime.preparing == .accurate)
        finish.yield()
        await pending.value
        #expect(runtime.engine.id == "accurate")
        #expect(runtime.progress == nil)
    }

    @Test func aRecordingStartedDuringDownloadDelaysActivation() async {
        let runtime = SpeechProfileRuntime(active: .balanced) { profile, _ in
            TestEngine(id: profile.rawValue)
        } persist: { _ in
        }
        var recording = true
        let pending = Task { await runtime.prepare(.fast) { !recording } }
        while !runtime.waitingForIdle { await Task.yield() }
        #expect(runtime.active == .balanced)
        #expect(runtime.engine.id == "balanced")
        recording = false
        await pending.value
        #expect(runtime.active == .fast)
        #expect(!runtime.waitingForIdle)
    }

    @Test func entireRecordingUsesTheEngineFromItsFirstSegment() async throws {
        let (calls, started) = AsyncStream.makeStream(of: Void.self)
        let (ready, finish) = AsyncStream.makeStream(of: Void.self)
        let runtime = SpeechProfileRuntime(active: .balanced) { profile, _ in
            TestEngine(
                id: profile == .balanced ? "first" : "second",
                onTranscribe: {
                    if profile == .balanced {
                        started.yield()
                        for await _ in ready { break }
                    }
                })
        } persist: { _ in
        }
        let transcriber = ProfileTranscriber(engine: { runtime.engine }, language: { "en" })
        let payload = PipelinePayload(samples: Signal.speech(duration: 1.3, sampleRate: 16_000), sampleRate: 16_000)
        let first = Task { try await transcriber.transcribe(payload) }
        for await _ in calls { break }
        await runtime.prepare(.fast)
        finish.finish()
        let text = try await first.value
        #expect(text.lowercased().components(separatedBy: "first").count > 2)
        #expect(!text.contains("second"))
        #expect(try await transcriber.transcribe(payload).lowercased().contains("second"))
    }
}

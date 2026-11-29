// Writes private microphone drafts and forwards their level-adjusted samples to Studio's preview.
import AVFoundation
import Foundation
import ReechoCore

final class MemoCapture: @unchecked Sendable {
    private let microphone = StudioMicrophone()
    private let queue = DispatchQueue(label: "app.reecho.studio.microphone")
    private let notify: @MainActor @Sendable (String) -> Void
    private let live: StudioLiveTranscription?
    private let meter: StudioInputMeter
    private let url: URL
    // Writer and level state are confined to queue.
    private var file: StudioAudioFile?
    private var level = StudioRecordingLevel(rate: Double(StudioLiveTranscription.sampleRate))
    private var paused = false
    private var resumedAt = -Double.infinity
    private var interrupted = false
    #if DEBUG
        @MainActor private var replay: Task<Void, Never>?
    #endif

    init(
        at url: URL, live: StudioLiveTranscription?, meter: StudioInputMeter,
        onUnexpectedFinish: @escaping @MainActor @Sendable (String) -> Void
    ) {
        self.url = url
        self.live = live
        self.meter = meter
        notify = onUnexpectedFinish
    }

    static func requestAccess() async -> Bool {
        #if DEBUG
            if fixture != nil { return true }
        #endif
        return await MicrophoneRecorder.requestPermission()
    }

    @MainActor func start() throws {
        #if DEBUG
            if let fixture = Self.fixture {
                try MeetingAudioImport.copy(from: fixture, to: url)
                replay = Task.detached { [url, live, meter] in await Self.replayDraft(at: url, into: live, meter: meter)
                }
                return
            }
        #endif
        try queue.sync { file = try StudioAudioFile(at: url, pcm16: true) }
        do {
            try microphone.start(on: queue) { [weak self] samples, _ in
                self?.write(samples)
            } onError: { [weak self] message in
                self?.interrupt(message)
            }
        } catch {
            queue.sync { file = nil }
            throw error
        }
    }

    @MainActor func setPaused(_ isPaused: Bool) {
        queue.sync {
            paused = isPaused
            if !isPaused { resumedAt = ProcessInfo.processInfo.systemUptime }
        }
        if isPaused { meter.reset() }
    }

    @discardableResult
    @MainActor func stop() -> URL {
        #if DEBUG
            replay?.cancel()
            replay = nil
        #endif
        microphone.stop()
        queue.sync { file = nil }
        return url
    }

    private func write(_ samples: [Float]) {
        guard let file, !interrupted, !paused else { return }
        let bufferStart =
            ProcessInfo.processInfo.systemUptime
            - Double(samples.count) / Double(StudioLiveTranscription.sampleRate)
        guard bufferStart >= resumedAt else { return }
        do {
            try file.write(samples)
            meter.consume(samples)
            if let live { live.append(level.microphoneSamples(samples)) }
        } catch {
            interrupt(error.localizedDescription)
        }
    }

    private func interrupt(_ message: String) {
        guard file != nil, !interrupted else { return }
        interrupted = true
        Task { @MainActor in notify(message) }
    }

    #if DEBUG
        private static var fixture: URL? {
            ProcessInfo.processInfo.environment["REECHO_DEBUG_AUDIO"].map { URL(fileURLWithPath: $0) }
        }

        private static func replayDraft(at url: URL, into live: StudioLiveTranscription?, meter: StudioInputMeter) async
        {
            defer { meter.reset() }
            do {
                let file = try AVAudioFile(forReading: url)
                let rate = file.processingFormat.sampleRate
                guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: UInt32(rate / 8))
                else { return }
                let clock = ContinuousClock()
                let start = clock.now
                var level = StudioRecordingLevel(rate: rate)
                while file.framePosition < file.length {
                    try file.read(into: buffer)
                    guard buffer.frameLength > 0 else { return }
                    try await clock.sleep(until: start + .seconds(Double(file.framePosition) / rate))
                    let samples = PCMBuffer.monoSamples(buffer)
                    meter.consume(samples)
                    if let live { live.append(level.microphoneSamples(samples)) }
                }
                try await Task.sleep(for: .milliseconds(500))
                live?.append(Array(repeating: 0, count: Int(rate / 2)))
            } catch {}
        }
    #endif
}

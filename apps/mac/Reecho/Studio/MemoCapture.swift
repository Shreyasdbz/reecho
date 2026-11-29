// Streams uncompressed mono audio to a private draft; file-driven debug sessions never open the microphone.

import AVFoundation
import Foundation
import ReechoCore

@MainActor
final class MemoCapture: NSObject, AVAudioRecorderDelegate {
    private var recorder: AVAudioRecorder?
    private var url: URL?
    private let onUnexpectedFinish: @MainActor (String?) -> Void

    init(onUnexpectedFinish: @escaping @MainActor (String?) -> Void) {
        self.onUnexpectedFinish = onUnexpectedFinish
    }

    static func requestAccess() async -> Bool {
        #if DEBUG
            if fixture != nil { return true }
        #endif
        return await MicrophoneRecorder.requestPermission()
    }

    func start(at url: URL) throws {
        #if DEBUG
            if let fixture {
                let input = try AVAudioFile(forReading: fixture)
                let output = try AVAudioFile(forWriting: url, settings: input.processingFormat.settings)
                guard let buffer = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: 16_384) else {
                    throw MemoError.invalidAudio
                }
                while input.framePosition < input.length {
                    try input.read(into: buffer)
                    guard buffer.frameLength > 0 else { throw MemoError.invalidAudio }
                    try output.write(from: buffer)
                }
                self.url = url
                return
            }
        #endif
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
        ]
        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.delegate = self
        guard recorder.prepareToRecord(), recorder.record() else { throw MemoError.cannotRecord }
        self.recorder = recorder
        self.url = url
    }

    @discardableResult
    func stop() -> URL? {
        recorder?.delegate = nil
        recorder?.stop()
        recorder = nil
        defer { url = nil }
        return url
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            self?.onUnexpectedFinish(flag ? nil : "Recording stopped unexpectedly. The captured audio was kept.")
        }
    }

    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: (any Error)?) {
        Task { @MainActor [weak self] in
            self?.onUnexpectedFinish(error?.localizedDescription ?? "Recording stopped unexpectedly.")
        }
    }

    #if DEBUG
        private static var fixture: URL? {
            ProcessInfo.processInfo.environment["REECHO_DEBUG_AUDIO"].map { URL(fileURLWithPath: $0) }
        }
        private var fixture: URL? { Self.fixture }
    #endif
}

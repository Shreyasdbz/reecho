// Records only the chosen app's audio and the microphone. Screen frames are never requested.
@preconcurrency import AVFoundation
import AppKit
import CoreAudio
import ReechoCore
@preconcurrency import ScreenCaptureKit

@available(macOS 15, *)
final class CallAudioCapture: NSObject, SCStreamDelegate, SCStreamOutput,
    @unchecked Sendable
{
    private let queue = DispatchQueue(label: "app.reecho.studio.call-audio")
    private let microphone = CallMicrophone()
    private let notify: @MainActor @Sendable (String) -> Void
    private var stream: SCStream?
    private var inputListener: AudioObjectPropertyListenerBlock?
    private var appObserver: NSObjectProtocol?
    private var defaultInputAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultInputDevice, mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)
    // All audio state below belongs to queue.
    private let format: AVAudioFormat
    private var file: AVAudioFile?
    private var timeline = MeetingAudioTimeline()
    private var appConverter: AVAudioConverter?
    private var stopping = false
    private var clocks: [MeetingAudioTimeline.Source: (pts: Double, arrival: Double)] = [:]
    private var firstArrival: Double?
    private var failure: String?
    private var heardMicrophone = false
    private var heardApplication = false

    init(at url: URL, onStop: @escaping @MainActor @Sendable (String) -> Void) throws {
        guard let mono = AVAudioFormat(standardFormatWithSampleRate: Double(MeetingAudioTimeline.rate), channels: 1)
        else { throw MemoError.invalidAudio }
        format = mono
        file = try AVAudioFile(forWriting: url, settings: mono.settings)
        notify = onStop
    }

    @MainActor func start(filter: SCContentFilter) async throws {
        let config = SCStreamConfiguration()
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.sampleRate = MeetingAudioTimeline.rate
        config.channelCount = 1
        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        self.stream = stream
        do {
            try microphone.start(on: queue) { [weak self] samples, time in
                self?.mix(samples, at: time, source: .microphone)
            } onError: { [weak self] in
                self?.interrupted("Microphone capture was interrupted. Check the recording.")
            }
            try await stream.startCapture()
            if let message = queue.sync(execute: { failure }) { throw CaptureFailure(message: message) }
            let inputListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                self?.interrupted("The microphone changed. Start another recording to use the new input.")
            }
            if AudioObjectAddPropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject), &defaultInputAddress, queue, inputListener) == noErr
            {
                self.inputListener = inputListener
            }
            if #available(macOS 15.2, *) {
                let ids = Set(filter.includedApplications.map(\.processID))
                appObserver = NSWorkspace.shared.notificationCenter.addObserver(
                    forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
                ) { [weak self] notification in
                    guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                        ids.contains(app.processIdentifier)
                    else { return }
                    self?.interrupted("The call app closed. The recording has stopped.")
                }
            }
        } catch {
            _ = stop()
            throw error
        }
    }

    private struct CaptureFailure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    // Stop accepting new samples and finalize the CAF before Studio starts reading it.
    @MainActor func stop() -> String? {
        queue.sync { stopping = true }
        microphone.stop()
        if let appObserver { NSWorkspace.shared.notificationCenter.removeObserver(appObserver) }
        appObserver = nil
        if let inputListener {
            AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject), &defaultInputAddress, queue, inputListener)
        }
        inputListener = nil
        if let stream { stream.stopCapture { _ in } }
        stream = nil
        return queue.sync {
            do { try write(timeline.finish()) } catch { failure = error.localizedDescription }
            file = nil
            if let failure { return failure }
            if !heardApplication { return "No audio was heard from the selected app. Check the recording." }
            if !heardMicrophone { return "No sound was heard from your microphone. Check the recording." }
            return nil
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        interrupted("Call capture stopped. " + error.localizedDescription)
    }

    private func interrupted(_ message: String) {
        queue.async { [self] in
            guard file != nil, !stopping else { return }
            failure = message
            Task { @MainActor in notify(message) }
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio else { return }
        guard file != nil, failure == nil, sampleBuffer.isValid, sampleBuffer.numSamples > 0 else { return }
        do {
            let samples = try convertAppAudio(sampleBuffer)
            mix(samples, at: sampleBuffer.presentationTimeStamp.seconds, source: .application)
        } catch { interrupted("Call audio stopped. " + error.localizedDescription) }
    }

    private func mix(_ samples: [Float], at pts: Double, source: MeetingAudioTimeline.Source) {
        guard file != nil, failure == nil else { return }
        do {
            guard pts.isFinite else { throw MemoError.invalidAudio }
            let now = ProcessInfo.processInfo.systemUptime
            let first = firstArrival ?? now
            firstArrival = first
            let clock = clocks[source] ?? (pts: pts, arrival: now - first)
            clocks[source] = clock
            let position = max(0, clock.arrival + (pts - clock.pts))
            guard position.isFinite, position < Double(Int.max / MeetingAudioTimeline.rate) else {
                throw MemoError.invalidAudio
            }
            if source == .application && !heardApplication { heardApplication = samples.contains { abs($0) > 0.0005 } }
            if source == .microphone && !heardMicrophone { heardMicrophone = samples.contains { abs($0) > 0.0005 } }
            try write(
                timeline.add(samples, at: Int((position * Double(MeetingAudioTimeline.rate)).rounded()), from: source))
        } catch {
            let message = "Call capture was interrupted. " + error.localizedDescription
            failure = message
            Task { @MainActor in notify(message) }
        }
    }

    private func convertAppAudio(_ sample: CMSampleBuffer) throws -> [Float] {
        guard let desc = sample.formatDescription, sample.numSamples < 384_000 else { throw MemoError.invalidAudio }
        let input = AVAudioFormat(cmAudioFormatDescription: desc)
        guard input.sampleRate > 0,
            let buffer = AVAudioPCMBuffer(pcmFormat: input, frameCapacity: UInt32(sample.numSamples))
        else { throw MemoError.invalidAudio }
        buffer.frameLength = buffer.frameCapacity
        guard
            CMSampleBufferCopyPCMDataIntoAudioBufferList(
                sample, at: 0, frameCount: Int32(sample.numSamples), into: buffer.mutableAudioBufferList) == noErr
        else { throw MemoError.invalidAudio }
        if appConverter?.inputFormat != input {
            appConverter = AVAudioConverter(from: input, to: format)
            appConverter?.primeMethod = .none
        }
        let capacity = ceil(Double(buffer.frameLength) * format.sampleRate / input.sampleRate) + 32
        guard capacity < 80_032, let converter = appConverter,
            let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: UInt32(capacity))
        else { throw MemoError.invalidAudio }
        var fed = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, status in
            if fed {
                status.pointee = .noDataNow
                return nil
            }
            fed = true
            status.pointee = .haveData
            return buffer
        }
        guard status != .error, let channel = output.floatChannelData?[0] else { throw error ?? MemoError.invalidAudio }
        return Array(UnsafeBufferPointer(start: channel, count: Int(output.frameLength)))
    }

    private func write(_ samples: [Float]) throws {
        guard !samples.isEmpty, let file else { return }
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

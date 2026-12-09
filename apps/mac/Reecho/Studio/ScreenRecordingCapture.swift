// Writes the explicitly shared screen and microphone to a recoverable local movie.
@preconcurrency import AVFoundation
import ReechoCore
@preconcurrency import ScreenCaptureKit

@available(macOS 15, *)
final class ScreenRecordingCapture: NSObject, SCStreamDelegate, SCStreamOutput, @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.reecho.studio.screen-recording")
    private let movie: URL
    private let protect: @Sendable () throws -> Void
    private let onStop: @MainActor @Sendable (String) -> Void
    private let writer: AVAssetWriter
    private let video: AVAssetWriterInput
    private let microphone: AVAssetWriterInput
    private let configuration: SCStreamConfiguration
    @MainActor private var stream: SCStream?
    private var diskMonitor: DispatchSourceTimer?
    private var firstFrame: CMTime?
    private var lastVideoFrame = CMTime.invalid
    private var stopping = false
    private var failure: String?

    enum CaptureError: LocalizedError {
        case lowDisk, recordingUnavailable

        var errorDescription: String? {
            switch self {
            case .lowDisk: "There isn’t enough free space to keep recording. Free some space and try again."
            case .recordingUnavailable: "The screen recording couldn’t be started."
            }
        }
    }

    init(
        filter: SCContentFilter, movie: URL, protect: @escaping @Sendable () throws -> Void,
        onStop: @escaping @MainActor @Sendable (String) -> Void
    ) throws {
        self.movie = movie
        self.protect = protect
        self.onStop = onStop
        let scale = CGFloat(filter.pointPixelScale)
        let size = filter.contentRect.size
        let width = size.width * scale
        let height = size.height * scale
        guard width.isFinite, height.isFinite, width > 0, height > 0 else { throw CaptureError.recordingUnavailable }
        let ratio = min(1, 1920 / max(width, height))
        let config = SCStreamConfiguration()
        config.width = max(2, Int(width * ratio) / 2 * 2)
        config.height = max(2, Int(height * ratio) / 2 * 2)
        config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.captureMicrophone = true
        config.capturesAudio = false
        configuration = config
        writer = try AVAssetWriter(outputURL: movie, fileType: .mov)
        writer.movieFragmentInterval = CMTime(seconds: 5, preferredTimescale: 600)
        writer.initialMovieFragmentInterval = CMTime(seconds: 1, preferredTimescale: 600)
        video = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: config.width, AVVideoHeightKey: config.height,
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: 4_000_000, AVVideoMaxKeyFrameIntervalKey: 30,
                ],
            ])
        microphone = AVAssetWriterInput(
            mediaType: .audio,
            outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 1, AVSampleRateKey: 48_000,
                AVEncoderBitRateKey: 96_000,
            ])
        video.expectsMediaDataInRealTime = true
        microphone.expectsMediaDataInRealTime = true
        guard writer.canAdd(video), writer.canAdd(microphone) else { throw CaptureError.recordingUnavailable }
        writer.add(video)
        writer.add(microphone)
    }

    @MainActor func start(filter: SCContentFilter) async throws {
        guard hasDiskReserve else { throw CaptureError.lowDisk }
        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try stream.addStreamOutput(self, type: .microphone, sampleHandlerQueue: queue)
        self.stream = stream
        try await stream.startCapture()
        queue.async { [self] in
            guard !stopping, failure == nil else { return }
            let monitor = DispatchSource.makeTimerSource(queue: queue)
            monitor.schedule(deadline: .now() + .seconds(1), repeating: .seconds(1))
            monitor.setEventHandler { [weak self] in
                guard let self, !hasDiskReserve else { return }
                interrupt(CaptureError.lowDisk.localizedDescription)
            }
            diskMonitor = monitor
            monitor.resume()
        }
    }

    @MainActor func stop() async -> (hasMovie: Bool, warning: String?) {
        let stream = stream
        self.stream = nil
        queue.sync {
            stopping = true
            diskMonitor?.cancel()
            diskMonitor = nil
        }
        if let stream { try? await stream.stopCapture() }
        return await withCheckedContinuation { continuation in
            queue.async { [self] in
                guard writer.status == .writing else {
                    continuation.resume(returning: (firstFrame != nil, failure ?? writer.error?.localizedDescription))
                    return
                }
                video.markAsFinished()
                microphone.markAsFinished()
                writer.finishWriting { [self] in
                    continuation.resume(returning: (true, failure ?? writer.error?.localizedDescription))
                }
            }
        }
    }

    private var hasDiskReserve: Bool {
        var directory = movie.deletingLastPathComponent()
        directory.removeAllCachedResourceValues()
        guard let free = try? directory.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity
        else { return true }
        return free >= 256 * 1024 * 1024
    }

    private func interrupt(_ message: String) {
        guard !stopping, failure == nil else { return }
        failure = message
        Task { @MainActor [onStop] in onStop(message) }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        queue.async { [self] in interrupt("Screen sharing stopped. \(error.localizedDescription)") }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard !stopping, failure == nil, sample.isValid, CMSampleBufferDataIsReady(sample) else { return }
        let time = sample.presentationTimeStamp
        guard time.isNumeric else { return }
        if type == .screen {
            guard sample.imageBuffer != nil else { return }
            if firstFrame == nil {
                guard writer.startWriting() else {
                    interrupt(
                        writer.error?.localizedDescription ?? CaptureError.recordingUnavailable.localizedDescription)
                    return
                }
                writer.startSession(atSourceTime: time)
                firstFrame = time
                do { try protect() } catch {
                    interrupt(error.localizedDescription)
                    return
                }
            }
            guard time > lastVideoFrame || !lastVideoFrame.isValid, video.isReadyForMoreMediaData else { return }
            if video.append(sample) { lastVideoFrame = time } else { writerFailed() }
        } else if type == .microphone, let firstFrame, time >= firstFrame, microphone.isReadyForMoreMediaData {
            if !microphone.append(sample) { writerFailed() }
        }
    }

    private func writerFailed() {
        interrupt(writer.error?.localizedDescription ?? "The screen recording couldn’t continue.")
    }
}

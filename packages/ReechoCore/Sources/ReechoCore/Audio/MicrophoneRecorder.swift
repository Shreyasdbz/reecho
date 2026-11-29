// MicrophoneRecorder.swift
// The only code that touches audio hardware: taps the default input device,
// converts each buffer to mono and appends it to a CaptureBuffer. Kept thin
// because it cannot run in CI; everything it calls is tested separately.

#if canImport(AVFoundation)
    import AVFoundation

    /// Errors raised when a recording cannot start.
    public enum MicrophoneError: Error, Equatable, CustomStringConvertible {
        case noInputDevice
        case permissionDenied
        case alreadyRecording

        /// The display text, so a failed session shows a sentence and not a case name.
        public var description: String { message }

        /// Short text for display.
        public var message: String {
            switch self {
            case .noInputDevice: "No microphone found"
            case .permissionDenied: "Microphone access is denied; allow it in System Settings"
            case .alreadyRecording: "Already recording"
            }
        }
    }

    /// Conversion of Core Audio buffers into the pipeline's sample format.
    public enum PCMBuffer {
        /// The buffer's frames as mono samples, averaging channels. Empty for non-float formats.
        public static func monoSamples(_ buffer: AVAudioPCMBuffer) -> [Float] {
            guard let channels = buffer.floatChannelData else { return [] }
            let frames = Int(buffer.frameLength)
            let channelCount = Int(buffer.format.channelCount)
            guard channelCount > 1 else { return Array(UnsafeBufferPointer(start: channels[0], count: frames)) }
            let scale = 1 / Float(channelCount)
            return (0..<frames).map { frame in
                (0..<channelCount).reduce(Float(0)) { $0 + channels[$1][frame] } * scale
            }
        }

        /// Reads a whole audio file as mono samples at the file's own sample rate.
        public static func load(contentsOf url: URL) throws -> PipelinePayload {
            let file = try AVAudioFile(forReading: url)
            let format = file.processingFormat
            guard file.length > 0,
                let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length))
            else { return PipelinePayload(samples: [], sampleRate: format.sampleRate) }
            try file.read(into: buffer)
            return PipelinePayload(samples: monoSamples(buffer), sampleRate: format.sampleRate)
        }
    }

    /// Records from the default input device.
    public final class MicrophoneRecorder: @unchecked Sendable {
        // Opening the audio engine can prompt for microphone access. Construct it under the recording lock.
        private lazy var engine = AVAudioEngine()
        private let lock = NSLock()
        private var capture: CaptureBuffer?

        public init() {}

        /// Whether an audio input device is present.
        public static var hasInputDevice: Bool { AVCaptureDevice.default(for: .audio) != nil }

        /// Asks for microphone access if it has not been decided yet.
        public static func requestPermission() async -> Bool {
            await AVCaptureDevice.requestAccess(for: .audio)
        }

        /// Starts recording. `onLevel` is called on the audio thread with the level of each block.
        public func start(onLevel: @escaping @Sendable (AudioLevel) -> Void = { _ in }) throws {
            lock.lock()
            defer { lock.unlock() }
            guard capture == nil else { throw MicrophoneError.alreadyRecording }
            guard Self.hasInputDevice else { throw MicrophoneError.noInputDevice }
            guard AVCaptureDevice.authorizationStatus(for: .audio) != .denied else {
                throw MicrophoneError.permissionDenied
            }
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { throw MicrophoneError.noInputDevice }
            let buffer = CaptureBuffer(sampleRate: format.sampleRate)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { block, _ in
                onLevel(buffer.append(PCMBuffer.monoSamples(block)))
            }
            engine.prepare()
            do {
                try engine.start()
            } catch {
                input.removeTap(onBus: 0)
                throw error
            }
            capture = buffer
        }

        /// Stops recording and returns what was captured, or `nil` when no recording was in progress.
        public func stop() -> PipelinePayload? {
            lock.lock()
            defer { lock.unlock() }
            guard let buffer = capture else { return nil }
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            capture = nil
            return buffer.payload()
        }
    }

    extension MicrophoneRecorder: RecordingSource {
        public func startRecording(onLevel: @escaping @Sendable (AudioLevel) -> Void) throws {
            try start(onLevel: onLevel)
        }
        public func stopRecording() -> PipelinePayload? { stop() }
    }
#endif

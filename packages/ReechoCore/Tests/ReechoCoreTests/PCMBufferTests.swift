#if canImport(AVFoundation)
    import AVFoundation
    import Testing

    @testable import ReechoCore

    @Suite struct PCMBufferTests {
        private func buffer(channels: [[Float]], sampleRate: Double = 48_000) throws -> AVAudioPCMBuffer {
            let format = try #require(
                AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: AVAudioChannelCount(channels.count)))
            let frames = AVAudioFrameCount(channels[0].count)
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
            buffer.frameLength = frames
            let data = try #require(buffer.floatChannelData)
            for (channel, samples) in channels.enumerated() {
                for (frame, sample) in samples.enumerated() { data[channel][frame] = sample }
            }
            return buffer
        }

        @Test func monoBufferIsCopied() throws {
            #expect(PCMBuffer.monoSamples(try buffer(channels: [[0.1, -0.2, 0.3]])) == [0.1, -0.2, 0.3])
        }

        @Test func stereoBufferIsAveraged() throws {
            #expect(PCMBuffer.monoSamples(try buffer(channels: [[1, 0.5, -1], [0, 0.5, 1]])) == [0.5, 0.5, 0])
        }

        @Test func integerFormatYieldsNoSamples() throws {
            let format = try #require(
                AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: false))
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4))
            buffer.frameLength = 4
            #expect(PCMBuffer.monoSamples(buffer).isEmpty)
        }

        @Test func loadsAnAudioFileAndRunsItThroughPreprocessing() async throws {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("reecho-\(UUID()).wav")
            defer { try? FileManager.default.removeItem(at: url) }
            let recording =
                Signal.silence(duration: 0.5, sampleRate: 44_100) + Signal.speech(duration: 1, sampleRate: 44_100)
                + Signal.silence(duration: 0.5, sampleRate: 44_100)
            let source = try buffer(channels: [recording, recording], sampleRate: 44_100)
            do {
                let file = try AVAudioFile(forWriting: url, settings: source.format.settings)
                try file.write(from: source)
            }
            let loaded = try PCMBuffer.load(contentsOf: url)
            #expect(loaded.sampleRate == 44_100)
            #expect(loaded.samples.count == recording.count)

            let result = try await Pipeline(Pipeline.audioPreprocessing()).run(loaded)
            #expect(result.payload.sampleRate == 16_000)
            #expect(abs(result.payload.duration - 1.3) < 0.06)
        }

        @Test func emptyFileLoadsAsNoAudio() throws {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("reecho-\(UUID()).wav")
            defer { try? FileManager.default.removeItem(at: url) }
            let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
            do { _ = try AVAudioFile(forWriting: url, settings: format.settings) }
            #expect(try !PCMBuffer.load(contentsOf: url).containsAudio)
        }

        @Test func missingFileThrows() {
            #expect(throws: (any Error).self) {
                try PCMBuffer.load(contentsOf: URL(fileURLWithPath: "/nonexistent/reecho.wav"))
            }
        }

        @Test func microphoneErrorsHaveDistinctMessages() {
            let errors: [MicrophoneError] = [.noInputDevice, .permissionDenied, .alreadyRecording]
            #expect(Set(errors.map(\.message)).count == 3)
            #expect(String(describing: MicrophoneError.noInputDevice) == MicrophoneError.noInputDevice.message)
        }

        @Test func stoppingARecorderThatNeverStartedReturnsNothing() {
            #expect(MicrophoneRecorder().stop() == nil)
        }
    }
#endif

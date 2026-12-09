// Verifies caption layer windows and why video export can be unavailable.

#if os(macOS)
    @preconcurrency import AVFoundation
    import Testing

    @testable import ReechoCore

    @Suite struct CaptionedVideoTests {
        @Test func layerWindowsKeepGapsAndClipAtVideoEnd() throws {
            let cues = try CaptionedVideo.layerCues(
                [
                    MemoPassage(start: 0, end: 0.5, text: "Ready."),
                    MemoPassage(start: 1.125, end: 3.4, text: "Café & tea."),
                    MemoPassage(start: 4, end: 5, text: "Beyond the video."),
                ],
                speakerTurns: [MeetingTurn(speaker: 1, start: 1, end: 4).named("Dr. Lee")], videoEnd: 2_750)
            #expect(cues.map(\.start) == [0, 1_125])
            #expect(cues.map(\.end) == [500, 2_750])
            #expect(cues.map(\.beginTime) == [AVCoreAnimationBeginTimeAtZero, AVCoreAnimationBeginTimeAtZero + 1.125])
            #expect(cues.map(\.duration) == [0.5, 1.625])
            #expect(cues.last?.lines == ["Dr. Lee: Café & tea."])
        }

        @Test func longCorrectedLabelKeepsEveryLayerWithinTwoLines() throws {
            let name = String(repeating: "A", count: 95)
            let cues = try CaptionedVideo.layerCues(
                [MemoPassage(start: 0, end: 4, text: "Please open the blue notebook.")],
                speakerTurns: [MeetingTurn(speaker: 1, start: 0, end: 4).named(name)], videoEnd: 4_000)
            #expect(cues.count == 2)
            #expect(cues.map(\.start) == [0, 2_000])
            #expect(cues.map(\.end) == [2_000, 4_000])
            #expect(cues.allSatisfy { $0.lines.count <= 2 && $0.lines.allSatisfy { $0.count <= 42 } })
            #expect(cues.flatMap(\.lines).joined().hasPrefix("\(name):"))
            #expect(cues.last?.lines.joined(separator: " ").hasSuffix("blue notebook.") == true)
        }

        @MainActor @Test func burnsTailCaptionOverTheLastVideoFrame() async throws {
            let tmp = TemporaryDatabase()
            try FileManager.default.createDirectory(at: tmp.directory, withIntermediateDirectories: true)
            let source = try await makeMovieWithAudioTail(in: tmp.directory)
            let asset = AVURLAsset(url: source)
            let video = try #require(await asset.loadTracks(withMediaType: .video).first)
            let audio = try #require(await asset.loadTracks(withMediaType: .audio).first)
            #expect(try await video.load(.timeRange).duration.seconds == 1)
            #expect(try await audio.load(.timeRange).duration.seconds == 3)

            let output = tmp.directory.appendingPathComponent("Captioned.mp4")
            try await CaptionedVideo.render(
                source: source, to: output,
                passages: [MemoPassage(start: 2, end: 2.75, text: "The blue notebook is ready.")],
                speakerTurns: []
            ) { _ in }

            let result = AVURLAsset(url: output)
            #expect(abs(try await result.load(.duration).seconds - 3) < 0.05)
            let frames = AVAssetImageGenerator(asset: result)
            frames.requestedTimeToleranceBefore = .zero
            frames.requestedTimeToleranceAfter = .zero
            let first = try await frames.image(at: .zero).image
            let gap = try await frames.image(at: CMTime(value: 3, timescale: 2)).image
            let caption = try await frames.image(at: CMTime(value: 9, timescale: 4)).image
            #expect(try green(in: first, x: 60, y: 40) < 120)
            #expect(try green(in: gap, x: 60, y: 40) > 200)
            #expect(try green(in: caption, x: 60, y: 40) > 200)
            #expect(try green(in: gap, x: 20, y: 107) > 200)
            #expect(try green(in: caption, x: 20, y: 107) < 120)
        }

        @MainActor private func makeMovieWithAudioTail(in directory: URL) async throws -> URL {
            let movie = directory.appendingPathComponent("Short.mov")
            let writer = try AVAssetWriter(outputURL: movie, fileType: .mov)
            let input = AVAssetWriterInput(
                mediaType: .video,
                outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 120, AVVideoHeightKey: 120])
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(
                assetWriterInput: input,
                sourcePixelBufferAttributes: [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                    kCVPixelBufferWidthKey as String: 120,
                    kCVPixelBufferHeightKey as String: 120,
                ])
            writer.add(input)
            try #require(writer.startWriting())
            writer.startSession(atSourceTime: .zero)
            for frame in 0..<2 {
                while !input.isReadyForMoreMediaData, writer.status == .writing {
                    try await Task.sleep(for: .milliseconds(5))
                }
                let pool = try #require(adaptor.pixelBufferPool)
                var buffer: CVPixelBuffer?
                try #require(CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess)
                let image = try #require(buffer)
                CVPixelBufferLockBaseAddress(image, [])
                let bytes = CVPixelBufferGetBaseAddress(image)?.assumingMemoryBound(to: UInt8.self)
                for y in 0..<120 {
                    for x in 0..<120 {
                        let pixel = bytes?.advanced(by: y * CVPixelBufferGetBytesPerRow(image) + x * 4)
                        pixel?[0] = 0
                        pixel?[1] = frame == 0 ? 0 : 255
                        pixel?[2] = frame == 0 ? 255 : 0
                        pixel?[3] = 255
                    }
                }
                CVPixelBufferUnlockBaseAddress(image, [])
                try #require(adaptor.append(image, withPresentationTime: CMTime(value: Int64(frame), timescale: 2)))
            }
            writer.endSession(atSourceTime: CMTime(value: 1, timescale: 1))
            input.markAsFinished()
            await writer.finishWriting()
            try #require(writer.status == .completed)

            let audio = directory.appendingPathComponent("Long.wav")
            let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
            do {
                let file = try AVAudioFile(forWriting: audio, settings: format.settings)
                let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48_000))
                buffer.frameLength = 48_000
                try #require(buffer.floatChannelData?[0]).initialize(repeating: 0, count: 48_000)
                try file.write(from: buffer)
            }
            let combined = AVMutableComposition()
            for (url, mediaType) in [(movie, AVMediaType.video), (audio, .audio)] {
                let asset = AVURLAsset(url: url)
                let track = try #require(await asset.loadTracks(withMediaType: mediaType).first)
                let target = try #require(
                    combined.addMutableTrack(withMediaType: mediaType, preferredTrackID: kCMPersistentTrackID_Invalid))
                try target.insertTimeRange(try await track.load(.timeRange), of: track, at: .zero)
            }
            let session = try #require(
                AVAssetExportSession(asset: combined, presetName: AVAssetExportPresetPassthrough))
            let fixture = directory.appendingPathComponent("Combined.mov")
            session.outputURL = fixture
            session.outputFileType = .mov
            await session.export()
            try #require(session.status == .completed)
            return fixture
        }

        private func green(in image: CGImage, x: Int, y: Int) throws -> UInt8 {
            let pixel = try #require(image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
            let context = try #require(
                CGContext(
                    data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return try #require(context.data).load(fromByteOffset: 1, as: UInt8.self)
        }

        @Test func distinguishesUnavailableStates() {
            func state(
                screen: Bool = true, draft: Bool = false, video: Bool = true, _ passages: [MemoPassage] = []
            ) -> CaptionedVideo.Unavailable? {
                CaptionedVideo.unavailable(isScreenRecording: screen, isDraft: draft, hasVideo: video) { passages }
            }
            #expect(state(screen: false) == .audioOnly)
            #expect(state(draft: true) == .draft)
            #expect(state(video: false) == .missingVideo)
            #expect(state() == .noTimings)
            #expect(state([MemoPassage(start: 0, end: 1, text: "  ")]) == .noTimings)
            #expect(state([MemoPassage(start: 2, end: 1, text: "Hello.")]) == .invalidTimings)
            #expect(state([MemoPassage(start: 0, end: 1, text: "Hello.")]) == nil)
        }
    }
#endif

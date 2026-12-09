// Burns Studio's corrected caption cues into a separate local movie.

#if os(macOS)
    @preconcurrency import AVFoundation
    import AppKit

    /// Plans and renders Studio's captioned video copy.
    public enum CaptionedVideo {
        /// An explanation for a recording that cannot be exported.
        public enum Unavailable: String, Error, LocalizedError, Hashable, Sendable {
            case audioOnly = "Only screen recordings can be exported as video."
            case draft = "In Studio, choose Save & Transcribe before exporting."
            case missingVideo = "The original video is missing."
            case noTimings = "Open the recording’s transcript in Studio to add playback timings."
            case invalidTimings = "This recording’s caption timings can’t be used."

            public var errorDescription: String? { rawValue }
        }

        static func unavailable(
            isScreenRecording: Bool, isDraft: Bool, hasVideo: Bool, passages: () throws -> [MemoPassage]
        ) -> Unavailable? {
            guard isScreenRecording else { return .audioOnly }
            guard !isDraft else { return .draft }
            guard hasVideo else { return .missingVideo }
            do {
                _ = try CaptionExport.makeCues(passages())
                return nil
            } catch CaptionExport.ExportError.noTimedPassages {
                return .noTimings
            } catch {
                return .invalidTimings
            }
        }

        struct LayerCue: Equatable {
            let start: Int
            let end: Int
            let lines: [String]

            var beginTime: CFTimeInterval { AVCoreAnimationBeginTimeAtZero + Double(start) / 1_000 }
            var duration: CFTimeInterval { Double(end - start) / 1_000 }
        }

        static func layerCues(
            _ passages: [MemoPassage], speakerTurns: [MeetingTurn], videoEnd: Int
        ) throws -> [LayerCue] {
            let cues = try CaptionExport.makeCues(passages, speakerTurns: speakerTurns).flatMap { cue -> [LayerCue] in
                let end = min(videoEnd, cue.end)
                guard end > cue.start else { return [] }
                let chunks = stride(from: 0, to: cue.lines.count, by: 2).map {
                    Array(cue.lines[$0..<min($0 + 2, cue.lines.count)])
                }
                let duration = end - cue.start
                guard chunks.count <= duration else { throw Unavailable.invalidTimings }
                return chunks.enumerated().map { index, lines in
                    LayerCue(
                        start: cue.start + duration * index / chunks.count,
                        end: cue.start + duration * (index + 1) / chunks.count,
                        lines: lines.map { $0.replacingOccurrences(of: "\0", with: "\u{FFFD}") })
                }
            }
            guard !cues.isEmpty else { throw Unavailable.invalidTimings }
            return cues
        }

        /// Renders to an unused local file. Callers publish the completed file or discard it on cancellation.
        @MainActor public static func render(
            source: URL, to output: URL, passages: [MemoPassage], speakerTurns: [MeetingTurn],
            progress: @escaping @MainActor (Double) -> Void
        ) async throws {
            let asset = AVURLAsset(url: source, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
            guard let track = try await asset.loadTracks(withMediaType: .video).first else {
                throw Unavailable.missingVideo
            }
            let (naturalSize, transform, frameRate, timeRange) = try await track.load(
                .naturalSize, .preferredTransform, .nominalFrameRate, .timeRange)
            let duration = try await asset.load(.duration)
            let end = duration.seconds
            guard (0...Double(UInt32.max)).contains(end), end > 0 else { throw Unavailable.missingVideo }
            let cues = try layerCues(passages, speakerTurns: speakerTurns, videoEnd: Int(end * 1_000))
            let bounds = CGRect(origin: .zero, size: naturalSize).applying(transform)
            guard bounds.width > 0, bounds.height > 0, bounds.width.isFinite, bounds.height.isFinite else {
                throw Unavailable.missingVideo
            }
            let size = CGSize(width: ceil(bounds.width / 2) * 2, height: ceil(bounds.height / 2) * 2)
            let exportAsset: AVAsset
            let exportTrack: AVAssetTrack
            if CMTimeRangeGetEnd(timeRange) < duration {
                let extended = try await holdLastFrame(of: track, range: timeRange, in: asset, until: duration)
                exportAsset = extended.asset
                exportTrack = extended.video
            } else {
                exportAsset = asset
                exportTrack = track
            }
            let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: exportTrack)
            layer.setTransform(
                transform.concatenating(CGAffineTransform(translationX: -bounds.minX, y: -bounds.minY)), at: .zero)
            let instruction = AVMutableVideoCompositionInstruction()
            instruction.timeRange = CMTimeRange(start: .zero, duration: duration)
            instruction.layerInstructions = [layer]
            let composition = AVMutableVideoComposition()
            composition.instructions = [instruction]
            composition.renderSize = size
            let fps = frameRate.isFinite ? min(60, max(24, frameRate.rounded())) : 30
            composition.frameDuration = CMTime(value: 1, timescale: Int32(fps))
            composition.animationTool = animationTool(size: size, cues: cues)

            guard let session = AVAssetExportSession(asset: exportAsset, presetName: AVAssetExportPresetHighestQuality)
            else {
                throw CocoaError(.fileWriteUnknown)
            }
            session.videoComposition = composition
            let fileType: AVFileType = output.pathExtension.lowercased() == "mov" ? .mov : .mp4
            try Task.checkCancellation()
            let monitor = Task { @MainActor in
                while !Task.isCancelled {
                    progress(Double(session.progress))
                    try? await Task.sleep(for: .milliseconds(120))
                }
            }
            defer { monitor.cancel() }
            if #available(macOS 15, *) {
                try await session.export(to: output, as: fileType)
            } else {
                session.outputURL = output
                session.outputFileType = fileType
                await withTaskCancellationHandler(
                    operation: { @MainActor in
                        await withCheckedContinuation { continuation in
                            session.exportAsynchronously { continuation.resume() }
                        }
                    },
                    onCancel: {
                        Task { @MainActor in session.cancelExport() }
                    }, isolation: MainActor.shared)
                try Task.checkCancellation()
                guard session.status == .completed else { throw session.error ?? CocoaError(.fileWriteUnknown) }
            }
            try Task.checkCancellation()
            progress(1)
        }

        @MainActor private static func holdLastFrame(
            of track: AVAssetTrack, range: CMTimeRange, in asset: AVAsset, until duration: CMTime
        ) async throws -> (asset: AVComposition, video: AVCompositionTrack) {
            let end = CMTimeRangeGetEnd(range)
            let lastInstant = CMTimeSubtract(end, CMTime(value: 1, timescale: end.timescale))
            guard let cursor = track.makeSampleCursor(presentationTimeStamp: lastInstant) else {
                throw Unavailable.missingVideo
            }
            let lastFrame = max(range.start, cursor.presentationTimeStamp)
            guard lastFrame < end else { throw Unavailable.missingVideo }
            let composition = AVMutableComposition()
            guard
                let video = composition.addMutableTrack(
                    withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
            else { throw Unavailable.missingVideo }
            try video.insertTimeRange(range, of: track, at: range.start)
            video.scaleTimeRange(CMTimeRange(start: lastFrame, end: end), toDuration: duration - lastFrame)
            for audio in try await asset.loadTracks(withMediaType: .audio) {
                let audioRange = try await audio.load(.timeRange)
                guard
                    let destination = composition.addMutableTrack(
                        withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
                else { throw CocoaError(.fileWriteUnknown) }
                try destination.insertTimeRange(audioRange, of: audio, at: audioRange.start)
            }
            return (composition, video)
        }

        @MainActor private static func animationTool(
            size: CGSize, cues: [LayerCue]
        ) -> AVVideoCompositionCoreAnimationTool {
            let parent = CALayer()
            parent.frame = CGRect(origin: .zero, size: size)
            let video = CALayer()
            video.frame = parent.bounds
            parent.addSublayer(video)
            let margin = size.width * 0.07
            let padding = size.height * 0.013
            let textWidth = size.width - 2 * (margin + padding)
            let preferredSize = min(size.width * 0.052, size.height * 0.052)
            for cue in cues {
                let font = NSFont.systemFont(ofSize: preferredSize, weight: .semibold)
                let longest = cue.lines.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
                let fontSize = preferredSize * min(1, textWidth / max(1, longest))
                let fitted = NSFont.systemFont(ofSize: fontSize, weight: .semibold)
                let lineHeight = ceil(fontSize * 1.28)
                let height = lineHeight * CGFloat(cue.lines.count) + 2 * padding
                let backing = CALayer()
                backing.frame = CGRect(x: margin, y: size.height * 0.08, width: size.width - 2 * margin, height: height)
                backing.backgroundColor = NSColor.black.withAlphaComponent(0.76).cgColor
                backing.cornerRadius = padding * 0.55
                backing.opacity = 0
                for (index, line) in cue.lines.enumerated() {
                    let text = CATextLayer()
                    text.frame = CGRect(
                        x: padding, y: height - padding - CGFloat(index + 1) * lineHeight,
                        width: textWidth, height: lineHeight)
                    text.string = NSAttributedString(
                        string: line,
                        attributes: [
                            .font: fitted, .foregroundColor: NSColor.white,
                        ])
                    text.alignmentMode = .center
                    backing.addSublayer(text)
                }
                let visibility = CABasicAnimation(keyPath: "opacity")
                visibility.fromValue = 1
                visibility.toValue = 1
                visibility.beginTime = cue.beginTime
                visibility.duration = cue.duration
                visibility.isRemovedOnCompletion = false
                backing.add(visibility, forKey: "caption")
                parent.addSublayer(backing)
            }
            return AVVideoCompositionCoreAnimationTool(postProcessingAsVideoLayer: video, in: parent)
        }
    }
#endif

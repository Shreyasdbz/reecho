// Plays a private Studio movie and shows captions from its timed transcript.
@preconcurrency import AVFoundation
import AVKit
import ReechoCore
import SwiftUI

struct StudioVideoPlayer: View {
    let entry: MemoEntry
    let studio: StudioModel
    @State private var player: AVPlayer?
    @State private var time: TimeInterval = 0
    @State private var observation: Any?
    @State private var captions = true
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if let player {
                StudioMovieView(player: player)
                    .frame(minHeight: 180, idealHeight: 250, maxHeight: 340)
                    .accessibilityLabel("Screen recording video")
                    .disabled(studio.isBusy || studio.readAloud.content != nil)
                if !(studio.passages ?? []).isEmpty {
                    Toggle("Captions", isOn: $captions).toggleStyle(.switch)
                    if captions {
                        Text(studio.passages?.first { $0.contains(time) }?.text ?? "")
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(minHeight: 36, alignment: .topLeading)
                    }
                }
            } else if let message {
                Text(message).foregroundStyle(.secondary)
            } else {
                ProgressView("Opening video…").controlSize(.small)
            }
        }
        .task(id: entry.isDraft) { await open() }
        .onChange(of: studio.isBusy) { _, busy in if busy { player?.pause() } }
        .onChange(of: studio.readAloud.content) { _, content in if content != nil { player?.pause() } }
        .onDisappear(perform: close)
    }

    private func open() async {
        close()
        message = nil
        do {
            let store = try studio.store()
            let entry = entry
            let url = try await Task.detached { try store.readVideo(entry) { $0 } }.value
            let asset = AVURLAsset(url: url)
            guard try await asset.load(.isPlayable) else {
                message = "This video can’t be played. Its file is still on this Mac."
                return
            }
            try Task.checkCancellation()
            let player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
            observation = player.addPeriodicTimeObserver(
                forInterval: CMTime(value: 1, timescale: 12), queue: .main
            ) { value in
                MainActor.assumeIsolated { time = value.seconds }
            }
            self.player = player
        } catch is CancellationError {
        } catch {
            message = "This video can’t be opened. Its file is still on this Mac."
        }
    }

    private func close() {
        if let observation { player?.removeTimeObserver(observation) }
        observation = nil
        player?.pause()
        player = nil
        time = 0
    }
}

private struct StudioMovieView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        view.player = player
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }

    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) {
        view.player = nil
    }
}

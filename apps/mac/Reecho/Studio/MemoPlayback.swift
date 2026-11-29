import ReechoCore
import SwiftUI

struct MemoPlaybackBar: View {
    let studio: StudioModel

    var body: some View {
        HStack(spacing: 12) {
            Button {
                studio.togglePlayback()
            } label: {
                Image(systemName: studio.playing ? "pause.fill" : "play.fill")
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.bordered).buttonBorderShape(.circle)
            .accessibilityLabel(studio.playing ? "Pause Recording" : "Play Recording")
            .help(studio.playing ? "Pause recording" : "Play recording")
            .keyboardShortcut(.space, modifiers: [])
            .disabled(studio.loadingAudio)
            if studio.loadingAudio {
                ProgressView("Opening audio…").controlSize(.small)
            } else if studio.duration > 0 {
                TimelineView(.animation(minimumInterval: 0.2, paused: !studio.playing)) { _ in
                    VStack(spacing: 3) {
                        Slider(value: Binding(get: { studio.playhead }, set: studio.seek), in: 0...studio.duration) {
                            Text("Playback position")
                        }
                        .labelsHidden().accessibilityValue(clock(studio.playhead))
                        HStack {
                            Text(clock(studio.playhead))
                            Spacer()
                            Text(clock(studio.duration))
                        }
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            } else {
                Text("Play recording").foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func clock(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
    }
}

/// Use the player's clock for highlighting so pause and scrub follow the same position as the audio.
struct PassageReader: View {
    let studio: StudioModel
    let passages: [MemoPassage]
    let original: String
    let scroll: ScrollViewProxy

    var body: some View {
        if studio.playing || studio.playhead > 0 || !studio.speakerLabels.isEmpty {
            TimelineView(.animation(minimumInterval: 0.15, paused: !studio.playing)) { _ in
                let position = studio.playhead
                let current = passages.firstIndex { $0.contains(position) }
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(passages.indices, id: \.self) { index in
                        let passage = passages[index]
                        let active = (studio.playing || studio.playhead > 0) && current == index
                        if studio.speakerLabels.indices.contains(index), let number = studio.speakerLabels[index] {
                            Text("Speaker \(number) · estimate").font(.caption).foregroundStyle(.secondary)
                        }
                        Text(passage.text).textSelection(.enabled)
                            .padding(4)
                            .background(
                                active ? Color.accentColor.opacity(0.18) : .clear,
                                in: RoundedRectangle(cornerRadius: 4)
                            )
                            .accessibilityValue(active ? "Current passage" : "")
                            .id(index)
                    }
                }.onChange(of: current) { _, index in
                    if let index { scroll.scrollTo(index, anchor: .center) }
                }
            }
        } else {
            Text(original).lineSpacing(4).textSelection(.enabled)
        }
    }
}

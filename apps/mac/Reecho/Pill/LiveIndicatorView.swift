// LiveIndicatorView.swift
// Renders the Granola-style right-edge vertical live recording indicator:
// Reecho glyph + three live-level dots (static under Reduce Motion). Clicking
// opens the active note in Studio (or restores the minimized meeting overlay);
// hovering reveals Pause/Resume and Stop controls on the left; dragging slides
// vertically along the right edge.

import ReechoCore
import SwiftUI

struct LiveIndicatorView: View {
    let model: AppModel
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var isHovered = false

    var body: some View {
        let state = model.liveIndicatorState
        let showingControls = isHovered || debugForcedHover
        HStack(spacing: Spacing.xs + 2) {
            Spacer(minLength: 0)
            if state != .hidden {
                if showingControls {
                    hoverControls(for: state)
                        .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
                }
                capsule(for: state)
            }
        }
        .padding(.trailing, LiveIndicatorPanel.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .onHover { hovering in
            withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.24, dampingFraction: 0.85)) {
                isHovered = hovering
            }
        }
        .animation(
            reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.24, dampingFraction: 0.85),
            value: showingControls)
    }

    private var reduceMotion: Bool {
        #if DEBUG
            if let forced = model.pill.forcedReduceMotion { return forced }
        #endif
        return systemReduceMotion
    }

    private var debugForcedHover: Bool {
        #if DEBUG
            return model.pill.forcedLiveIndicatorHover
        #else
            return false
        #endif
    }

    private func capsule(for state: StudioRecordingIndicatorState) -> some View {
        let shape = Capsule(style: .continuous)
        return TimelineView(.periodic(from: .now, by: reduceMotion ? 0.5 : 0.09)) { timeline in
            let level = model.studio.liveMeter?.value ?? model.pill.level
            let tick = Int(timeline.date.timeIntervalSinceReferenceDate * 10)
            let dots = StudioRecordingIndicatorState.dotLevels(
                state: state, level: level, tick: tick, reduceMotion: reduceMotion)
            let dotTint = state == .paused ? Palette.pillWarning : Palette.pillLive

            Button {
                model.liveIndicatorClicked()
            } label: {
                VStack(spacing: 9) {
                    Image("MenuIdle")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 17, height: 17)
                        .foregroundStyle(Color(Palette.pillContent))
                    HStack(spacing: 3.5) {
                        ForEach(0..<dots.count, id: \.self) { index in
                            let intensity = dots[index]
                            Circle()
                                .fill(Color(dotTint).opacity(intensity))
                                .frame(width: 4, height: 4)
                                .scaleEffect(reduceMotion ? 1.0 : 0.82 + intensity * 0.28)
                        }
                    }
                }
                .frame(
                    width: EdgeIndicatorPlacement.capsuleSize.width,
                    height: EdgeIndicatorPlacement.capsuleSize.height
                )
                .background(Color(Palette.pillBackground))
                .clipShape(shape)
                .overlay(
                    shape.strokeBorder(
                        state == .paused
                            ? Color(Palette.pillWarning).opacity(0.55)
                            : Color(Palette.pillStroke))
                )
                .elevation(.floating)
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .simultaneousGesture(
                DragGesture(minimumDistance: OverlayPlacement.dragThreshold)
                    .onChanged { _ in model.dragLiveIndicatorChanged() }
                    .onEnded { _ in model.dragLiveIndicatorEnded() }
            )
            .contextMenu {
                Button("Open Note") { model.openStudioFromOverlay() }
                if state == .paused {
                    Button("Resume Recording") { model.studio.resume() }
                } else if !model.studio.isScreenRecording {
                    Button("Pause Recording") { model.studio.pause() }
                }
                Button("Stop and Save") { model.studio.stop() }
                Divider()
                Button("Reset Indicator Position") { model.resetLiveIndicatorPosition() }
            }
            .accessibilityLabel(state == .paused ? "Reecho recording paused" : "Reecho recording")
            .accessibilityHint(
                StudioRecordingIndicatorState.clickAction(
                    meetingOverlayEnabled: model.settings.values.meetingOverlayEnabled,
                    meetingOverlayMinimized: model.pill.isMeetingOverlayMinimized
                ) == .restoreMeetingOverlay
                    ? "Restore meeting overlay" : "Open active note in Studio"
            )
        }
    }

    private func hoverControls(for state: StudioRecordingIndicatorState) -> some View {
        let shape = Capsule(style: .continuous)
        return HStack(spacing: Spacing.xs) {
            if state == .paused {
                IndicatorControlButton(symbol: "play.fill", fill: Color(Palette.pillLive), label: "Resume") {
                    model.studio.resume()
                }
            } else if !model.studio.isScreenRecording {
                IndicatorControlButton(
                    symbol: "pause.fill", fill: Color(Palette.pillContentMuted).opacity(0.28), label: "Pause"
                ) {
                    model.studio.pause()
                }
            }
            IndicatorControlButton(symbol: "stop.fill", fill: Color(Palette.pillLive), label: "Stop and Save") {
                model.studio.stop()
            }
        }
        .padding(.horizontal, Spacing.xs + 2)
        .padding(.vertical, Spacing.xs)
        .background(Color(Palette.pillBackground))
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color(Palette.pillStroke)))
        .elevation(.floating)
    }
}

private struct IndicatorControlButton: View {
    let symbol: String
    let fill: Color
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(Color(Palette.pillContent))
                .frame(width: PillMetrics.buttonSize, height: PillMetrics.buttonSize)
                .background(fill, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }
}

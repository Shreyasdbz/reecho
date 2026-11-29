// PillView.swift
// Draws the unified floating overlay for the phase ReechoCore chose. Sizes,
// timings and what moves come from `PillSize` and `PillMotion`; this file
// holds shapes, colours and gesture wiring only.
// Design: docs/design/pill-motion-sound.md and docs/design/meeting-overlay.md.

import ReechoCore
import SwiftUI

struct PillView: View {
    let model: AppModel
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var shake = 0.0

    var body: some View {
        let phase = model.pillPhase
        let motion = PillMotion(reduceMotion: reduceMotion)
        let meetingExpanded = model.pill.isMeetingOverlayPinned || model.pill.isHovered
        let size = PillSize.size(
            for: phase, hovered: model.pill.isHovered, meetingExpanded: model.pill.isMeetingOverlayPinned)
        let visible = model.isPillVisible
        let shape = overlayShape(for: phase, meetingExpanded: meetingExpanded)
        VStack {
            Spacer(minLength: 0)
            if visible {
                content(phase, motion: motion, meetingExpanded: meetingExpanded)
                    .frame(width: size.width, height: size.height)
                    .background(background(phase))
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(outline(phase)))
                    .elevation(phase == .resting ? .flat : .floating)
                    .contentShape(shape)
                    .onHover { model.pill.isHovered = $0 }
                    .onTapGesture { model.pillClicked() }
                    .gesture(
                        DragGesture(minimumDistance: OverlayPlacement.dragThreshold)
                            .onChanged { _ in model.dragOverlayChanged(reduceMotion: reduceMotion) }
                            .onEnded { _ in model.dragOverlayEnded() }
                    )
                    .contextMenu {
                        if phase.isMeeting {
                            Button(model.pill.isMeetingOverlayPinned ? "Minimize Overlay" : "Keep Overlay Expanded") {
                                model.pill.isMeetingOverlayPinned.toggle()
                            }
                        }
                        Button("Reset Overlay Position") { model.resetOverlayPosition() }
                    }
                    .modifier(Shake(travel: motion.shakesOnError ? shake : 0))
                    .animation(resize(motion), value: size)
                    .animation(.easeOut(duration: motion.contentFade), value: phase.name)
                    .transition(
                        motion.resize == nil
                            ? .opacity
                            : .scale(scale: 0.65, anchor: .bottom).combined(with: .opacity)
                    )
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Reecho: \(accessibilityText(phase))")
            }
        }
        .padding(.bottom, PillPanel.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(resize(motion) ?? .easeOut(duration: motion.contentFade), value: visible)
        .onChange(of: model.pill.errors) {
            guard motion.shakesOnError else { return }
            shake = 0
            withAnimation(.linear(duration: PillMetrics.shakeDuration)) { shake = 1 }
        }
    }

    private var reduceMotion: Bool {
        #if DEBUG
            if let forced = model.pill.forcedReduceMotion { return forced }
        #endif
        return systemReduceMotion
    }

    private func overlayShape(for phase: PillPhase, meetingExpanded: Bool) -> RoundedRectangle {
        if meetingExpanded, case .meetingRecording(_, let preview) = phase, let preview, !preview.isEmpty {
            return RoundedRectangle(cornerRadius: 14, style: .continuous)
        }
        return RoundedRectangle(cornerRadius: 999, style: .continuous)
    }

    private func resize(_ motion: PillMotion) -> Animation? {
        motion.resize.map { .spring(response: $0.response, dampingFraction: $0.dampingFraction) }
    }

    private func background(_ phase: PillPhase) -> Color {
        Color(phase == .resting && !model.pill.isHovered ? Palette.pillBackgroundResting : Palette.pillBackground)
    }

    private func outline(_ phase: PillPhase) -> Color {
        switch phase {
        case .error: Color(Palette.pillError).opacity(0.65)
        case .meetingPaused: Color(Palette.pillWarning).opacity(0.55)
        case .resting: Color(Palette.pillStrokeResting)
        default: Color(Palette.pillStroke)
        }
    }

    @ViewBuilder
    private func content(_ phase: PillPhase, motion: PillMotion, meetingExpanded: Bool) -> some View {
        ZStack {
            switch phase {
            case .resting:
                if model.pill.isHovered {
                    Bars(
                        heights: [Float](repeating: Waveform.minimumHeight, count: Waveform.barCount),
                        tint: Palette.pillContentMuted
                    )
                    .padding(.horizontal, Spacing.sm)
                }
            case .recording(let handsFree):
                HStack(spacing: Spacing.xs + 2) {
                    if handsFree {
                        RoundButton(
                            symbol: "xmark", fill: Color(Palette.pillContentMuted).opacity(0.28), label: "Cancel"
                        ) {
                            model.controller.handle(.cancelRequested)
                        }
                        Image(systemName: "lock.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color(Palette.pillContentMuted))
                            .accessibilityHidden(true)
                    }
                    Bars(
                        heights: motion.waveformHeights(level: model.pill.level, tick: model.pill.tick),
                        tint: Palette.pillContent, accent: Palette.pillLive
                    )
                    .animation(
                        motion.waveformIsLively ? .easeOut(duration: PillMetrics.waveformStep) : nil,
                        value: model.pill.tick)
                    if handsFree {
                        RoundButton(symbol: "stop.fill", fill: Color(Palette.pillLive), label: "Stop") {
                            model.controller.handle(.stopRequested)
                        }
                    }
                }
                .padding(.horizontal, handsFree ? Spacing.sm : Spacing.sm + 2)
            case .processing:
                ProcessingPulse(travels: motion.processingTravels)
                    .accessibilityHidden(true)
            case .inserted:
                Checkmark(motion: motion)
            case .cancelled:
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(Palette.pillContentMuted))
            case .nothingHeard:
                Text("Didn't catch that").font(.caption.weight(.medium)).foregroundStyle(
                    Color(Palette.pillContentMuted))
            case .error(let alert):
                AlertRow(alert: alert, tint: Palette.pillError, symbol: "exclamationmark.circle.fill") {
                    model.perform($0)
                }
            case .attention(let alert):
                AlertRow(alert: alert, tint: Palette.pillWarning, symbol: "exclamationmark.triangle.fill") {
                    model.perform($0)
                }
            case .meetingRecording(let elapsed, let livePreview):
                if meetingExpanded {
                    MeetingRecordingRow(
                        model: model, fallbackElapsed: elapsed, livePreview: livePreview, motion: motion)
                } else {
                    MinimizedMeetingPill(phase: phase, model: model, motion: motion)
                }
            case .meetingPaused(let elapsed):
                if meetingExpanded {
                    MeetingPausedRow(model: model, elapsedSeconds: elapsed)
                } else {
                    MinimizedMeetingPill(phase: phase, model: model, motion: motion)
                }
            case .meetingSaving(let status):
                if meetingExpanded {
                    MeetingSavingRow(model: model, status: status, motion: motion)
                } else {
                    MinimizedMeetingPill(phase: phase, model: model, motion: motion)
                }
            }
        }
        .id(phase.name)
        .transition(.opacity)
    }

    private func accessibilityText(_ phase: PillPhase) -> String {
        switch phase {
        case .resting: "ready"
        case .recording(let handsFree): handsFree ? "listening, locked" : "listening"
        case .processing: "processing"
        case .inserted: "inserted"
        case .cancelled: "cancelled"
        case .nothingHeard: "nothing heard"
        case .error(let alert), .attention(let alert): alert.message
        case .meetingRecording(let elapsed, _):
            "meeting recording, \(MeetingOverlayState.formatElapsed(elapsed))"
        case .meetingPaused(let elapsed):
            "meeting paused, \(MeetingOverlayState.formatElapsed(elapsed))"
        case .meetingSaving(let status):
            "meeting \(status)"
        }
    }
}

/// Sizes and timings that belong to the pill's own drawing (docs/design/pill-motion-sound.md).
/// Its outer sizes and its spring are in ReechoCore (`PillSize`, `PillMotion`).
enum PillMetrics {
    static let barWidth = 2.5
    static let barGap = 2.0
    static let buttonSize = 18.0
    static let meetingBarCount = 7
    /// One step of the live waveform, seconds.
    static let waveformStep = 0.09
    static let shakeDuration = 0.32
    /// Points the pill moves sideways at the widest swing of the error shake.
    static let shakeTravel = 5.0
}

private struct MeetingRecordingRow: View {
    let model: AppModel
    let fallbackElapsed: Int
    let livePreview: String?
    let motion: PillMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: motion.waveformIsLively ? 0.08 : 0.5)) { timeline in
            let now = timeline.date
            let elapsed = model.studio.isRecording ? model.studio.elapsedSeconds(at: now) : fallbackElapsed
            let level = model.studio.liveMeter?.value ?? model.pill.level
            let tick = Int(now.timeIntervalSinceReferenceDate * 12)
            let pulseOpacity: Double =
                motion.waveformIsLively
                ? 0.55 + 0.45 * (0.5 + 0.5 * cos(now.timeIntervalSinceReferenceDate * .pi * 1.25))
                : 1.0
            let preview =
                model.studio.isRecording
                ? MeetingOverlayState.previewLine(from: model.studio.livePassages) ?? livePreview
                : livePreview

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Spacing.xs + 2) {
                    Circle()
                        .fill(Color(Palette.pillLive))
                        .frame(width: 6, height: 6)
                        .opacity(pulseOpacity)
                        .accessibilityHidden(true)
                    Bars(
                        heights: Waveform.heights(
                            level: motion.waveformIsLively ? level : 0.48,
                            tick: tick,
                            count: PillMetrics.meetingBarCount,
                            lively: motion.waveformIsLively),
                        tint: Palette.pillContent, accent: Palette.pillLive
                    )
                    .frame(width: 34, height: 14)
                    Text(MeetingOverlayState.formatElapsed(elapsed))
                        .font(.caption.monospacedDigit().weight(.medium))
                        .foregroundStyle(Color(Palette.pillContent))
                    Spacer(minLength: Spacing.xs)
                    HStack(spacing: Spacing.xs) {
                        RoundButton(
                            symbol: "pause.fill", fill: Color(Palette.pillContentMuted).opacity(0.28), label: "Pause"
                        ) {
                            model.studio.pause()
                        }
                        RoundButton(symbol: "stop.fill", fill: Color(Palette.pillLive), label: "Stop and Save") {
                            model.studio.stop()
                        }
                        RoundButton(
                            symbol: "arrow.up.forward", fill: Color(Palette.pillContentMuted).opacity(0.28),
                            label: "Open Note"
                        ) {
                            model.openStudioFromOverlay()
                        }
                        MeetingPinButton(model: model)
                    }
                }
                if let preview, !preview.isEmpty {
                    Text(preview)
                        .font(.caption2)
                        .foregroundStyle(Color(Palette.pillContentMuted))
                        .lineLimit(1)
                        .truncationMode(.head)
                }
            }
            .padding(.horizontal, Spacing.sm + 2)
            .padding(.vertical, Spacing.xxs)
        }
    }
}

private struct MeetingPausedRow: View {
    let model: AppModel
    let elapsedSeconds: Int

    var body: some View {
        HStack(spacing: Spacing.xs + 2) {
            Image(systemName: "pause.circle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color(Palette.pillWarning))
                .accessibilityHidden(true)
            Text("Paused")
                .font(.caption.weight(.medium))
                .foregroundStyle(Color(Palette.pillContentMuted))
            Text(MeetingOverlayState.formatElapsed(elapsedSeconds))
                .font(.caption.monospacedDigit().weight(.medium))
                .foregroundStyle(Color(Palette.pillContent))
            Spacer(minLength: Spacing.xs)
            HStack(spacing: Spacing.xs) {
                RoundButton(symbol: "play.fill", fill: Color(Palette.pillLive), label: "Resume") {
                    model.studio.resume()
                }
                RoundButton(symbol: "stop.fill", fill: Color(Palette.pillLive), label: "Stop and Save") {
                    model.studio.stop()
                }
                RoundButton(
                    symbol: "arrow.up.forward", fill: Color(Palette.pillContentMuted).opacity(0.28), label: "Open Note"
                ) {
                    model.openStudioFromOverlay()
                }
                MeetingPinButton(model: model)
            }
        }
        .padding(.horizontal, Spacing.sm + 2)
    }
}

private struct MeetingSavingRow: View {
    let model: AppModel
    let status: String
    let motion: PillMotion

    var body: some View {
        HStack(spacing: Spacing.xs + 2) {
            ProcessingPulse(travels: motion.processingTravels)
                .accessibilityHidden(true)
            Text(status)
                .font(.caption.weight(.medium))
                .foregroundStyle(Color(Palette.pillContent))
                .lineLimit(1)
            Spacer(minLength: Spacing.xs)
            HStack(spacing: Spacing.xs) {
                RoundButton(
                    symbol: "arrow.up.forward", fill: Color(Palette.pillContentMuted).opacity(0.28), label: "Open Note"
                ) {
                    model.openStudioFromOverlay()
                }
                MeetingPinButton(model: model)
            }
        }
        .padding(.horizontal, Spacing.sm + 2)
    }
}

/// Toggles between keeping the meeting overlay expanded and minimizing it to a small pill that expands on hover.
private struct MeetingPinButton: View {
    let model: AppModel

    var body: some View {
        let pinned = model.pill.isMeetingOverlayPinned
        Button {
            model.pill.isMeetingOverlayPinned.toggle()
        } label: {
            Image(systemName: pinned ? "minus" : "chevron.up")
                .font(.caption2.weight(.medium))
                .foregroundStyle(Color(Palette.pillContentMuted).opacity(0.75))
                .frame(width: PillMetrics.buttonSize, height: PillMetrics.buttonSize)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(pinned ? "Minimize overlay" : "Keep overlay expanded")
        .help(pinned ? "Minimize overlay (hover to expand)" : "Keep overlay expanded")
    }
}

/// Compact indicator shown when the meeting overlay is minimized and not hovered.
private struct MinimizedMeetingPill: View {
    let phase: PillPhase
    let model: AppModel
    let motion: PillMotion

    var body: some View {
        switch phase {
        case .meetingRecording:
            TimelineView(.periodic(from: .now, by: motion.waveformIsLively ? 0.1 : 0.5)) { timeline in
                let now = timeline.date
                let level = model.studio.liveMeter?.value ?? model.pill.level
                let tick = Int(now.timeIntervalSinceReferenceDate * 10)
                let pulseOpacity: Double =
                    motion.waveformIsLively
                    ? 0.55 + 0.45 * (0.5 + 0.5 * cos(now.timeIntervalSinceReferenceDate * .pi * 1.25))
                    : 1.0
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color(Palette.pillLive))
                        .frame(width: 5, height: 5)
                        .opacity(pulseOpacity)
                    Bars(
                        heights: Waveform.heights(
                            level: motion.waveformIsLively ? level : 0.45,
                            tick: tick,
                            count: 5,
                            lively: motion.waveformIsLively),
                        tint: Palette.pillContent, accent: Palette.pillLive
                    )
                    .frame(width: 22, height: 10)
                }
            }
        case .meetingPaused:
            HStack(spacing: 4) {
                Image(systemName: "pause.circle")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color(Palette.pillWarning))
                Circle()
                    .fill(Color(Palette.pillWarning).opacity(0.6))
                    .frame(width: 4, height: 4)
            }
        case .meetingSaving:
            ProcessingPulse(travels: motion.processingTravels)
                .scaleEffect(0.75)
        default:
            EmptyView()
        }
    }
}

/// A row of rounded bars; each height is a fraction of the row's height.
private struct Bars: View {
    let heights: [Float]
    let tint: ColorToken
    var accent: ColorToken?

    var body: some View {
        GeometryReader { area in
            HStack(spacing: PillMetrics.barGap) {
                ForEach(heights.indices, id: \.self) { index in
                    Capsule()
                        .fill(Color(abs(index - heights.count / 2) <= 1 ? accent ?? tint : tint))
                        .frame(
                            width: PillMetrics.barWidth,
                            height: max(PillMetrics.barWidth, area.size.height * 0.68 * CGFloat(heights[index])))
                }
            }
            .frame(width: area.size.width, height: area.size.height)
        }
    }
}

private struct ProcessingPulse: View {
    let travels: Bool

    var body: some View {
        if travels {
            TimelineView(.animation(minimumInterval: 1.0 / 20)) { timeline in
                segments(
                    PillMotion.processingOpacities(at: timeline.date.timeIntervalSinceReferenceDate, travels: true))
            }
        } else {
            segments(PillMotion.processingOpacities(at: 0, travels: false))
        }
    }

    private func segments(_ opacities: [Double]) -> some View {
        HStack(spacing: 3) {
            ForEach(opacities.indices, id: \.self) { index in
                Capsule()
                    .fill(Color(index == 1 ? Palette.pillLive : Palette.pillContentMuted))
                    .frame(width: index == 1 ? 14 : 6, height: 3.5)
                    .opacity(opacities[index])
            }
        }
        .padding(.horizontal, Spacing.xs + 2)
        .frame(height: 16)
        .background(Color(Palette.pillControl), in: Capsule())
    }
}

private struct Checkmark: View {
    let motion: PillMotion
    @State private var progress = 0.0

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 1, y: 5.5))
            path.addLine(to: CGPoint(x: 4.5, y: 9))
            path.addLine(to: CGPoint(x: 11.5, y: 1.5))
        }
        .trim(from: 0, to: motion.drawsCheckmark ? min(progress, 1) : 1)
        .stroke(Color(Palette.pillLive), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        .frame(width: 12.5, height: 10.5)
        .scaleEffect(motion.drawsCheckmark ? 0.65 + 0.35 * progress : 1)
        .onAppear {
            guard let spring = motion.resize else { return }
            withAnimation(.spring(response: spring.response, dampingFraction: spring.dampingFraction)) {
                progress = 1
            }
        }
    }
}

private struct RoundButton: View {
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
    }
}

private struct AlertRow: View {
    let alert: PillAlert
    let tint: ColorToken
    let symbol: String
    let perform: (HealthFix) -> Void

    var body: some View {
        HStack(spacing: Spacing.xs + 2) {
            Image(systemName: symbol).font(.caption.weight(.medium)).foregroundStyle(Color(tint))
            Text(alert.message).font(.caption.weight(.medium)).foregroundStyle(Color(Palette.pillContent)).lineLimit(1)
            if let fix = alert.fix {
                Button {
                    perform(fix)
                } label: {
                    Text(fix.shortTitle)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Color(Palette.pillBackground).opacity(1))
                        .padding(.horizontal, Spacing.xs + 2)
                        .padding(.vertical, Spacing.xxs)
                        .background(Color(Palette.pillContent), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(fix.title)
            }
        }
        .padding(.horizontal, Spacing.sm + 2)
    }
}

/// One short sideways shake: three swings that die out.
private struct Shake: GeometryEffect {
    var travel: Double
    var animatableData: Double {
        get { travel }
        set { travel = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let offset = PillMetrics.shakeTravel * sin(travel * .pi * 3) * (1 - travel)
        return ProjectionTransform(CGAffineTransform(translationX: offset, y: 0))
    }
}

// PillView.swift
// Draws the pill for the phase ReechoCore chose. Sizes, timings and what
// moves come from `PillSize` and `PillMotion`; this file holds shapes and
// colours only. Design: docs/design/pill-motion-sound.md.

import ReechoCore
import SwiftUI

struct PillView: View {
    let model: AppModel
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var shake = 0.0

    var body: some View {
        let phase = model.pillPhase
        let motion = PillMotion(reduceMotion: reduceMotion)
        let size = PillSize.size(for: phase, hovered: model.pill.isHovered)
        let visible = model.isPillVisible
        VStack {
            Spacer(minLength: 0)
            if visible {
                content(phase, motion: motion)
                    .frame(width: size.width, height: size.height)
                    .background(background(phase))
                    .clipShape(Capsule())
                    .overlay(
                        Capsule().strokeBorder(
                            outline(phase))
                    )
                    .elevation(phase == .resting ? .flat : .floating)
                    .contentShape(Capsule())
                    .onHover { model.pill.isHovered = $0 }
                    .onTapGesture { model.pillClicked() }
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

    private func resize(_ motion: PillMotion) -> Animation? {
        motion.resize.map { .spring(response: $0.response, dampingFraction: $0.dampingFraction) }
    }

    private func background(_ phase: PillPhase) -> Color {
        Color(phase == .resting && !model.pill.isHovered ? Palette.pillBackgroundResting : Palette.pillBackground)
    }

    private func outline(_ phase: PillPhase) -> Color {
        switch phase {
        case .error: Color(Palette.pillError).opacity(0.65)
        case .resting: Color(Palette.pillStrokeResting)
        default: Color(Palette.pillStroke)
        }
    }

    @ViewBuilder
    private func content(_ phase: PillPhase, motion: PillMotion) -> some View {
        ZStack {
            switch phase {
            case .resting:
                if model.pill.isHovered {
                    Bars(
                        heights: [Float](repeating: Waveform.minimumHeight, count: Waveform.barCount),
                        tint: Palette.pillContentMuted
                    )
                    .padding(.horizontal, Spacing.md)
                }
            case .recording(let handsFree):
                HStack(spacing: Spacing.sm) {
                    if handsFree {
                        RoundButton(symbol: "xmark", tint: Palette.pillControl, label: "Cancel") {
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
                        RoundButton(symbol: "stop.fill", tint: Palette.pillLive, label: "Stop") {
                            model.controller.handle(.stopRequested)
                        }
                    }
                }
                .padding(.horizontal, handsFree ? Spacing.xs : Spacing.md)
            case .processing:
                ProcessingPulse(travels: motion.processingTravels)
                    .accessibilityHidden(true)
            case .inserted:
                Checkmark(motion: motion)
            case .cancelled:
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(Palette.pillContentMuted))
                    .frame(width: PillMetrics.buttonSize, height: PillMetrics.buttonSize)
                    .background(Color(Palette.pillControl), in: Circle())
            case .nothingHeard:
                Text("Didn't catch that").font(.callout.weight(.medium)).foregroundStyle(
                    Color(Palette.pillContentMuted))
            case .error(let alert):
                AlertRow(alert: alert, tint: Palette.pillError, symbol: "exclamationmark.circle.fill") {
                    model.perform($0)
                }
            case .attention(let alert):
                AlertRow(alert: alert, tint: Palette.pillWarning, symbol: "exclamationmark.triangle.fill") {
                    model.perform($0)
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
        }
    }
}

/// Sizes and timings that belong to the pill's own drawing (docs/design/pill-motion-sound.md).
/// Its outer sizes and its spring are in ReechoCore (`PillSize`, `PillMotion`).
enum PillMetrics {
    static let barWidth = 3.0
    static let barGap = 2.5
    static let buttonSize = 20.0
    /// One step of the live waveform, seconds.
    static let waveformStep = 0.09
    static let shakeDuration = 0.32
    /// Points the pill moves sideways at the widest swing of the error shake.
    static let shakeTravel = 5.0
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
        HStack(spacing: Spacing.xs) {
            ForEach(opacities.indices, id: \.self) { index in
                Capsule()
                    .fill(Color(index == 1 ? Palette.pillLive : Palette.pillContentMuted))
                    .frame(width: index == 1 ? Spacing.lg : Spacing.sm, height: Spacing.xs)
                    .opacity(opacities[index])
            }
        }
        .padding(.horizontal, Spacing.sm)
        .frame(height: Spacing.lg)
        .background(Color(Palette.pillControl), in: Capsule())
    }
}

private struct Checkmark: View {
    let motion: PillMotion
    @State private var progress = 0.0

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 1, y: 6.5))
            path.addLine(to: CGPoint(x: 5, y: 10.5))
            path.addLine(to: CGPoint(x: 13, y: 1.5))
        }
        .trim(from: 0, to: motion.drawsCheckmark ? min(progress, 1) : 1)
        .stroke(Color(Palette.pillContent), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        .frame(width: 14, height: 12)
        .frame(width: PillMetrics.buttonSize, height: PillMetrics.buttonSize)
        .background(Color(Palette.pillLive), in: Circle())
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
    let tint: ColorToken
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.caption.weight(.bold))
                .imageScale(.small)
                .foregroundStyle(Color(Palette.pillContent))
                .frame(width: PillMetrics.buttonSize, height: PillMetrics.buttonSize)
                .background(Color(tint), in: Circle())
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
        HStack(spacing: Spacing.sm) {
            Image(systemName: symbol).font(.callout.weight(.medium)).foregroundStyle(Color(tint))
            Text(alert.message).font(.callout.weight(.medium)).foregroundStyle(Color(Palette.pillContent)).lineLimit(1)
            if let fix = alert.fix {
                Button {
                    perform(fix)
                } label: {
                    Text(fix.shortTitle)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color(Palette.pillBackground).opacity(1))
                        .padding(.horizontal, Spacing.sm)
                        .padding(.vertical, Spacing.xxs + 1)
                        .background(Color(Palette.pillContent), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(fix.title)
            }
        }
        .padding(.horizontal, Spacing.md - Spacing.xxs)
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

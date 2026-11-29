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
                            Color(phase == .resting ? Palette.pillStrokeResting : Palette.pillStroke))
                    )
                    .elevation(phase == .resting ? .flat : .floating)
                    .contentShape(Capsule())
                    .onHover { model.pill.isHovered = $0 }
                    .onTapGesture { model.pillClicked() }
                    .modifier(Shake(travel: shake))
                    .animation(resize(motion), value: size)
                    .animation(.easeOut(duration: motion.contentFade), value: phase.name)
                    .transition(.opacity)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Reecho: \(accessibilityText(phase))")
            }
        }
        .padding(.bottom, PillPanel.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: motion.contentFade), value: visible)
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

    @ViewBuilder
    private func content(_ phase: PillPhase, motion: PillMotion) -> some View {
        ZStack {
            switch phase {
            case .resting:
                if model.pill.isHovered {
                    Bars(heights: [Float](repeating: Waveform.minimumHeight, count: Waveform.barCount))
                        .foregroundStyle(Color(Palette.pillContentMuted))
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
                        heights: Waveform.heights(
                            level: model.pill.level, tick: model.pill.tick, lively: motion.waveformIsLively)
                    )
                    .foregroundStyle(Color(Palette.pillContent))
                    .animation(.linear(duration: PillMetrics.waveformStep), value: model.pill.tick)
                    if handsFree {
                        RoundButton(symbol: "stop.fill", tint: Palette.pillLive, label: "Stop") {
                            model.controller.handle(.stopRequested)
                        }
                    }
                }
                .padding(.horizontal, handsFree ? Spacing.xs : Spacing.md)
            case .processing:
                ProcessingDots(travels: motion.processingTravels)
                    .foregroundStyle(Color(Palette.pillContent))
                    .accessibilityHidden(true)
            case .inserted:
                Checkmark(draws: motion.drawsCheckmark)
            case .cancelled:
                Image(systemName: "xmark").font(.callout.weight(.medium)).foregroundStyle(
                    Color(Palette.pillContentMuted))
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
    static let checkmarkDraw = 0.22
    static let shakeDuration = 0.32
    /// Points the pill moves sideways at the widest swing of the error shake.
    static let shakeTravel = 5.0
}

/// A row of rounded bars; each height is a fraction of the row's height.
private struct Bars: View {
    let heights: [Float]

    var body: some View {
        GeometryReader { area in
            HStack(spacing: PillMetrics.barGap) {
                ForEach(heights.indices, id: \.self) { index in
                    Capsule().frame(
                        width: PillMetrics.barWidth,
                        height: max(PillMetrics.barWidth, area.size.height * 0.62 * CGFloat(heights[index])))
                }
            }
            .frame(width: area.size.width, height: area.size.height)
        }
    }
}

private struct ProcessingDots: View {
    let travels: Bool

    var body: some View {
        if travels {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                dots(PillMotion.processingOpacities(at: timeline.date.timeIntervalSinceReferenceDate, travels: true))
            }
        } else {
            dots(PillMotion.processingOpacities(at: 0, travels: false))
        }
    }

    private func dots(_ opacities: [Double]) -> some View {
        HStack(spacing: Spacing.sm) {
            ForEach(opacities.indices, id: \.self) { index in
                Circle().frame(width: 5, height: 5).opacity(opacities[index])
            }
        }
    }
}

private struct Checkmark: View {
    let draws: Bool
    @State private var progress = 0.0

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 1, y: 6.5))
            path.addLine(to: CGPoint(x: 5, y: 10.5))
            path.addLine(to: CGPoint(x: 13, y: 1.5))
        }
        .trim(from: 0, to: draws ? progress : 1)
        .stroke(Color(Palette.pillContent), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        .frame(width: 14, height: 12)
        .onAppear {
            withAnimation(.easeOut(duration: PillMetrics.checkmarkDraw)) { progress = 1 }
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

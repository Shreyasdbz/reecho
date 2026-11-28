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
                    .overlay(Capsule().strokeBorder(.white.opacity(phase == .resting ? 0.28 : 0.16), lineWidth: 1))
                    .shadow(color: .black.opacity(phase == .resting ? 0 : 0.28), radius: 6, y: 2)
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
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: motion.contentFade), value: visible)
        .onChange(of: model.pill.errors) {
            guard motion.shakesOnError else { return }
            shake = 0
            withAnimation(.linear(duration: 0.32)) { shake = 1 }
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
        .black.opacity(phase == .resting && !model.pill.isHovered ? 0.55 : 0.88)
    }

    @ViewBuilder
    private func content(_ phase: PillPhase, motion: PillMotion) -> some View {
        ZStack {
            switch phase {
            case .resting:
                if model.pill.isHovered {
                    Bars(heights: [Float](repeating: Waveform.minimumHeight, count: Waveform.barCount))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.horizontal, 12)
                }
            case .recording(let handsFree):
                HStack(spacing: 8) {
                    if handsFree {
                        RoundButton(symbol: "xmark", tint: .white.opacity(0.18), label: "Cancel") {
                            model.controller.handle(.cancelRequested)
                        }
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.7))
                            .accessibilityHidden(true)
                    }
                    Bars(
                        heights: Waveform.heights(
                            level: model.pill.level, tick: model.pill.tick, lively: motion.waveformIsLively)
                    )
                    .foregroundStyle(.white)
                    .animation(.linear(duration: 0.09), value: model.pill.tick)
                    if handsFree {
                        RoundButton(symbol: "stop.fill", tint: Color(red: 0.92, green: 0.26, blue: 0.24), label: "Stop")
                        {
                            model.controller.handle(.stopRequested)
                        }
                    }
                }
                .padding(.horizontal, handsFree ? 5 : 14)
            case .processing:
                ProcessingBars(travels: motion.processingTravels)
                    .foregroundStyle(.white.opacity(0.62))
                    .padding(.horizontal, 14)
            case .inserted:
                Checkmark(draws: motion.drawsCheckmark)
            case .cancelled:
                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(
                    .white.opacity(0.6))
            case .nothingHeard:
                Text("Didn't catch that").font(.system(size: 12)).foregroundStyle(.white.opacity(0.8))
            case .error(let alert):
                AlertRow(
                    alert: alert, tint: Color(red: 1, green: 0.42, blue: 0.36), symbol: "exclamationmark.circle.fill"
                ) { model.perform($0) }
            case .attention(let alert):
                AlertRow(
                    alert: alert, tint: Color(red: 1, green: 0.78, blue: 0.26), symbol: "exclamationmark.triangle.fill"
                ) { model.perform($0) }
            }
        }
        .id(phase.name)
        .transition(.opacity)
    }

    private func accessibilityText(_ phase: PillPhase) -> String {
        switch phase {
        case .resting: "ready"
        case .recording(let handsFree): handsFree ? "listening, locked" : "listening"
        case .processing: "transcribing"
        case .inserted: "inserted"
        case .cancelled: "cancelled"
        case .nothingHeard: "nothing heard"
        case .error(let alert), .attention(let alert): alert.message
        }
    }
}

/// A row of rounded bars; each height is a fraction of the row's height.
private struct Bars: View {
    let heights: [Float]

    var body: some View {
        GeometryReader { area in
            HStack(spacing: 2.5) {
                ForEach(heights.indices, id: \.self) { index in
                    Capsule().frame(width: 3, height: max(3, area.size.height * 0.62 * CGFloat(heights[index])))
                }
            }
            .frame(width: area.size.width, height: area.size.height)
        }
    }
}

private struct ProcessingBars: View {
    let travels: Bool

    var body: some View {
        if travels {
            TimelineView(.animation) { timeline in
                Bars(
                    heights: Waveform.processingHeights(
                        phase: timeline.date.timeIntervalSinceReferenceDate * 9))
            }
        } else {
            Bars(heights: Waveform.processingHeights(phase: 0, travels: false))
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
        .stroke(.white, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        .frame(width: 14, height: 12)
        .onAppear {
            withAnimation(.easeOut(duration: 0.22)) { progress = 1 }
        }
    }
}

private struct RoundButton: View {
    let symbol: String
    let tint: Color
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(tint, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private struct AlertRow: View {
    let alert: PillAlert
    let tint: Color
    let symbol: String
    let perform: (HealthFix) -> Void

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(tint)
            Text(alert.message).font(.system(size: 12)).foregroundStyle(.white).lineLimit(1)
            if let fix = alert.fix {
                Button {
                    perform(fix)
                } label: {
                    Text(fix.shortTitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(.white, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(fix.title)
            }
        }
        .padding(.horizontal, 10)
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
        let offset = 5 * sin(travel * .pi * 3) * (1 - travel)
        return ProjectionTransform(CGAffineTransform(translationX: offset, y: 0))
    }
}

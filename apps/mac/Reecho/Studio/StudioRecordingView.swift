// Presents an active Studio capture and its temporary transcript.

import ReechoCore
import SwiftUI

struct StudioRecordingView: View {
    let studio: StudioModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let title = studio.liveTitle {
            VStack(alignment: .leading, spacing: 0) {
                captureHeader(title)
                Divider()
                transcriptPreview
            }
        } else {
            sessionActions.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func captureHeader(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text(title).font(.largeTitle.weight(.regular)).lineLimit(2)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: Spacing.lg) {
                switch studio.phase {
                case .recording(let started, let accumulated):
                    Label("Recording", systemImage: "record.circle.fill")
                        .font(.callout.weight(.medium)).foregroundStyle(Color.accentColor)
                    Text(
                        timerInterval: started.addingTimeInterval(-accumulated)...Date.distantFuture, countsDown: false
                    )
                    .font(.title3.monospacedDigit())
                    .accessibilityLabel("Elapsed time")
                    if let meter = studio.liveMeter {
                        StudioLevelView(meter: meter)
                    }
                case .paused(let accumulated):
                    Label("Paused", systemImage: "pause.circle.fill")
                        .font(.callout.weight(.medium)).foregroundStyle(.secondary)
                    Text(MeetingOverlayState.formatElapsed(Int(accumulated)))
                        .font(.title3.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Elapsed time")
                default:
                    EmptyView()
                }
                Spacer(minLength: 0)
                sessionActions
            }
        }
        .padding(.horizontal, Spacing.xl)
        .padding(.vertical, Spacing.lg)
        .background(.thinMaterial)
    }

    private var sessionActions: some View {
        VStack(spacing: Spacing.sm) {
            switch studio.phase {
            case .recording:
                HStack(spacing: Spacing.sm) {
                    Button("Pause", systemImage: "pause.fill") { studio.pause() }
                        .controlSize(.large)
                    Button("Stop & Save", systemImage: "stop.fill") { studio.stop() }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .keyboardShortcut(.return, modifiers: .command)
                        .help("Save this recording (⌘Return)")
                }
            case .paused:
                HStack(spacing: Spacing.sm) {
                    Button("Resume", systemImage: "play.fill") { studio.resume() }
                        .controlSize(.large)
                    Button("Stop & Save", systemImage: "stop.fill") { studio.stop() }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .keyboardShortcut(.return, modifiers: .command)
                        .help("Save this recording (⌘Return)")
                }
            case .detecting:
                ProgressView("Finding speakers…").controlSize(.small)
                Button("Stop Speaker Detection") { studio.cancelTranscription() }
            case .transcribing:
                ProgressView("Finalizing transcript…").controlSize(.small)
                Button("Transcribe Later") { studio.cancelTranscription() }
            case .importing: ProgressView("Importing meeting audio…")
            case .choosingApp: ProgressView("Choose the app playing your call…")
            case .preparing: ProgressView("Opening microphone…")
            case .saving: ProgressView("Saving recording…")
            case .cancelling: ProgressView("Stopping transcription…")
            case .deleting: ProgressView("Deleting recording…")
            case .idle: EmptyView()
            }
        }
    }

    private var transcriptPreview: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack {
                Label("Live Transcript", systemImage: "text.bubble")
                    .font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Text("Preview").font(.caption)
                    .padding(.horizontal, Spacing.sm).padding(.vertical, Spacing.xs)
                    .background(.quaternary, in: Capsule())
            }
            if studio.liveUnavailable && studio.isRecording {
                Text("Live preview is unavailable. Reecho will try to transcribe the saved audio.")
                    .font(.callout).foregroundStyle(.secondary)
            } else if studio.livePassages.isEmpty {
                Text(
                    studio.isRecording
                        ? "Waiting for the first words…" : "The final transcript will appear after processing."
                )
                .font(.callout).foregroundStyle(.secondary)
            }
            GeometryReader { geometry in
                ScrollViewReader { scroll in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: Spacing.sm) {
                            ForEach(studio.livePassages.indices, id: \.self) { index in
                                passage(at: index)
                                    .transition(
                                        reduceMotion
                                            ? .identity
                                            : .asymmetric(
                                                insertion: .opacity.combined(with: .offset(y: Spacing.sm)),
                                                removal: .identity))
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .bottomLeading)
                        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: studio.livePassages.count)
                    }
                    .onChange(of: studio.livePassages.count, initial: true) { _, count in
                        guard count > 0 else { return }
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) {
                            scroll.scrollTo(count - 1, anchor: .bottom)
                        }
                    }
                }
            }
        }
        .padding(Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func passage(at index: Int) -> some View {
        let latest = index == studio.livePassages.count - 1
        return Text(studio.livePassages[index])
            .font(.body).lineSpacing(5).textSelection(.enabled)
            .foregroundStyle(latest ? .primary : .secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .background(
                latest ? Color.accentColor.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 7))
    }
}

private struct StudioLevelView: View {
    let meter: StudioInputMeter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: reduceMotion ? 0.16 : 0.06)) { _ in
            let level = Double(meter.value)
            HStack(spacing: 3) {
                ForEach(0..<12) { bar in
                    let activation = min(1, max(0, level * 12 - Double(bar)))
                    Capsule()
                        .fill(Color.primary.opacity(0.12))
                        .overlay {
                            Capsule().fill(Color.accentColor.opacity(activation))
                        }
                        .frame(width: 3, height: reduceMotion ? 14 : 5 + activation * (8 + Double(bar) * 0.5))
                }
            }
            .frame(height: 19)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: level)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Input level")
            .accessibilityValue(level.formatted(.percent.precision(.fractionLength(0))))
        }
        .help("Captured audio level")
    }
}

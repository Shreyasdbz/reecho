// Presents an active Studio capture and its temporary transcript.

import ReechoCore
import SwiftUI

struct StudioRecordingView: View {
    let studio: StudioModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let title = studio.liveTitle {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.largeTitle.weight(.regular))
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Spacing.xl)
                    .padding(.vertical, Spacing.lg)
                Divider()
                transcriptPreview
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
                    studio.isRecordingOrPaused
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

struct StudioSessionBar: View {
    let studio: StudioModel
    let showsLive: Bool
    let toggleLive: () -> Void

    var body: some View {
        if studio.isBusy {
            VStack(spacing: 0) {
                Divider()
                Group {
                    if case .recording(let started, let accumulated) = studio.phase {
                        recordingBar(paused: false) {
                            Label("Recording", systemImage: "record.circle")
                                .foregroundStyle(Color.accentColor)
                                .accessibilityLabel("Recording")
                                .help("Recording")
                            elapsedTime(
                                Text(
                                    timerInterval: started.addingTimeInterval(-accumulated)...Date.distantFuture,
                                    countsDown: false)
                            )
                            if let meter = studio.liveMeter {
                                StudioLevelView(meter: meter)
                            }
                        }
                    } else if case .paused(let accumulated) = studio.phase {
                        recordingBar(paused: true) {
                            Label("Paused", systemImage: "pause.circle")
                                .foregroundStyle(.secondary)
                                .accessibilityLabel("Paused")
                                .help("Paused")
                            elapsedTime(Text(MeetingOverlayState.formatElapsed(Int(accumulated))))
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        adaptiveBar {
                            ProgressView().controlSize(.small)
                            Text(status).foregroundStyle(.secondary).help(status)
                        } controls: {
                            if studio.liveTitle != nil {
                                liveButton
                            }
                            if studio.phase == .detecting {
                                Button("Stop Speaker Detection", systemImage: "stop") {
                                    studio.cancelTranscription()
                                }
                                .accessibilityLabel("Stop Speaker Detection")
                                .help("Stop Speaker Detection")
                            } else if studio.phase == .transcribing {
                                Button("Transcribe Later", systemImage: "clock") { studio.cancelTranscription() }
                                    .accessibilityLabel("Transcribe Later")
                                    .help("Transcribe Later")
                            }
                        }
                    }
                }
                .font(.callout)
                .lineLimit(1)
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.sm)
                .background(.bar)
            }
        } else if let notice = studio.captureNotice {
            VStack(spacing: 0) {
                Divider()
                HStack(alignment: .top, spacing: Spacing.sm) {
                    Image(systemName: "info.circle").accessibilityHidden(true)
                    Text(notice)
                        .lineLimit(3)
                        .help(notice)
                    Spacer(minLength: 0)
                    Button("Dismiss Recording Notice", systemImage: "xmark", action: studio.dismissCaptureNotice)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help("Dismiss recording notice")
                }
                .font(.callout)
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.sm)
                .background(.bar)
            }
        }
    }

    private func elapsedTime(_ text: Text) -> some View {
        text.monospacedDigit().accessibilityLabel(Text("Elapsed recording time: \(text)"))
    }

    private func recordingBar(paused: Bool, @ViewBuilder status: () -> some View) -> some View {
        adaptiveBar(status: status) {
            if !studio.isScreenRecording {
                liveButton
            }
            if paused {
                Button("Resume", systemImage: "play") { studio.resume() }
                    .accessibilityLabel("Resume")
                    .help("Resume")
            } else if !studio.isScreenRecording {
                Button("Pause", systemImage: "pause") { studio.pause() }
                    .accessibilityLabel("Pause")
                    .help("Pause")
            }
            Button("Stop & Save", systemImage: "stop.fill") { studio.stop() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
                .accessibilityLabel("Stop & Save")
                .help("Stop & Save (⌘Return)")
        }
    }

    private func adaptiveBar<Status: View, Controls: View>(
        @ViewBuilder status: () -> Status, @ViewBuilder controls: () -> Controls
    ) -> some View {
        let status = HStack(spacing: Spacing.md, content: status)
        let controls = HStack(spacing: Spacing.md, content: controls)
            .fixedSize(horizontal: true, vertical: false)

        return ViewThatFits(in: .horizontal) {
            barRow(status, controls)
            barRow(status.labelStyle(.iconOnly), controls.labelStyle(.iconOnly))
        }
    }

    private func barRow<Status: View, Controls: View>(_ status: Status, _ controls: Controls) -> some View {
        HStack(spacing: Spacing.md) {
            status
            Spacer(minLength: 0)
            controls
        }
    }

    private var liveButton: some View {
        Button(
            showsLive ? "Library" : "Live Transcript",
            systemImage: showsLive ? "books.vertical" : "text.bubble", action: toggleLive
        )
        .accessibilityLabel(showsLive ? "Library" : "Live Transcript")
        .help(showsLive ? "Library — Browse recordings without stopping" : "Live Transcript — Open in Studio")
    }

    private var status: String {
        switch studio.phase {
        case .preparing: studio.isScreenRecording ? "Preparing screen recording…" : "Opening microphone…"
        case .choosingApp: "Choose the app playing your call…"
        case .choosingScreen: "Choose a display or window…"
        case .importing: "Importing meeting audio…"
        case .saving: "Saving recording…"
        case .transcribing: "Finalizing transcript…"
        case .detecting: "Finding speakers…"
        case .cancelling: "Stopping transcription…"
        case .deleting: "Deleting recording…"
        case .paused: "Recording paused"
        case .idle, .recording: ""
        }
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

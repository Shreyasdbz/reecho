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
                if case .recording(let start) = studio.phase {
                    Label("Recording", systemImage: "record.circle.fill")
                        .font(.callout.weight(.medium)).foregroundStyle(Color.accentColor)
                    Text(timerInterval: start...Date.distantFuture, countsDown: false)
                        .font(.title3.monospacedDigit())
                        .accessibilityLabel("Elapsed time")
                    if let meter = studio.liveMeter {
                        StudioLevelView(meter: meter)
                    }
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
                Button("Stop & Save", systemImage: "stop.fill") { studio.stop() }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .keyboardShortcut(.return, modifiers: .command)
                    .help("Save this recording (⌘Return)")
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
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Spacing.sm) {
                        ForEach(studio.livePassages.indices, id: \.self) { index in
                            passage(at: index)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: studio.livePassages.count) { _, count in
                    guard count > 0 else { return }
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
                        scroll.scrollTo(count - 1, anchor: .bottom)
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
            .font(.body).lineSpacing(4).textSelection(.enabled)
            .foregroundStyle(latest ? .primary : .secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.sm)
            .background(
                latest ? Color.accentColor.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 7))
    }
}

private struct StudioLevelView: View {
    let meter: StudioInputMeter

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
            let level = meter.value
            HStack(spacing: 3) {
                ForEach(0..<12) { bar in
                    Capsule()
                        .fill(level > Float(bar) / 12 ? Color.accentColor : Color.primary.opacity(0.12))
                        .frame(width: 3, height: 14)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Input level")
            .accessibilityValue(level.formatted(.percent.precision(.fractionLength(0))))
        }
        .help("Captured audio level")
    }
}

// Renders sourced excerpts separately from Studio's transcript and notes.
import AppKit
import ReechoCore
import SwiftUI

struct StudioSummarySection: View {
    let studio: StudioModel
    let automatic: Bool
    let openModels: () -> Void
    @State private var expanded = true
    @State private var confirmsDeletion = false

    private var summaries: StudioSummaries { studio.summaries }
    private var busy: Bool { summaries.generating || summaries.loading || summaries.deleting }

    var body: some View {
        if automatic || summaries.summary != nil || summaries.availability == .available || busy {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack {
                    Text("Summary").font(.headline).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if summaries.summary != nil { actions }
                }
                if summaries.generating {
                    ProgressView("Generating summary…")
                        .controlSize(.small).foregroundStyle(.secondary)
                } else if summaries.loading {
                    ProgressView("Loading summary…")
                        .controlSize(.small).foregroundStyle(.secondary)
                }
                if let message = summaries.message {
                    Text(message).font(.callout).foregroundStyle(.secondary)
                }
                if let summary = summaries.summary {
                    if expanded {
                        Text("Generated summary · Check these excerpts against the transcript.")
                            .font(.caption).foregroundStyle(.secondary)
                        excerpts("Overview", summary.overview)
                        excerpts("Key points", summary.keyPoints)
                        excerpts("Possible action items", summary.actions)
                        excerpts("Possible decisions", summary.decisions)
                    }
                } else if !busy {
                    if summaries.availability == .available {
                        Button("Generate Summary") {
                            expanded = true
                            studio.generateSummary()
                        }
                    } else if automatic {
                        Text(unavailableMessage).font(.callout).foregroundStyle(.secondary)
                        if summaries.fallback.state != .unsupported {
                            Button("Download Summary Model…", action: openModels)
                        }
                    }
                }
                Divider().padding(.top, Spacing.xs)
            }
            .confirmationDialog(
                "Delete this summary?", isPresented: $confirmsDeletion, titleVisibility: .visible
            ) {
                Button("Delete Summary", role: .destructive) { summaries.delete() }
            } message: {
                Text("The audio, transcript and notes will stay in your library.")
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                summaries.refreshAvailability()
            }
        }
    }

    private var actions: some View {
        Menu {
            Button(expanded ? "Hide Summary" : "Show Summary") { expanded.toggle() }
            Button("Regenerate Summary") {
                expanded = true
                studio.generateSummary()
            }
            .disabled(busy || summaries.availability != .available)
            Button("Delete Summary…", role: .destructive) { confirmsDeletion = true }
                .disabled(busy)
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .accessibilityLabel("Summary actions")
        .help("Summary actions")
        .fixedSize()
    }

    @ViewBuilder private func excerpts(_ title: String, _ values: [SummaryExcerpt]) -> some View {
        if !values.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title).font(.subheadline.weight(.semibold)).accessibilityAddTraits(.isHeader)
                ForEach(values, id: \.id) { excerpt in
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        if let seconds = excerpt.start, studio.duration > 0 {
                            let time = Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
                            Button(time) {
                                studio.seek(to: seconds)
                                if !studio.playing { studio.togglePlayback() }
                            }
                            .buttonStyle(.link)
                            .font(.caption.monospacedDigit())
                            .accessibilityLabel("Play supporting passage at \(time)")
                            .disabled(studio.isBusy || studio.loadingAudio)
                        }
                        Text(excerpt.text).font(.callout).textSelection(.enabled)
                    }
                }
            }
        }
    }

    private var unavailableMessage: String {
        switch summaries.availability {
        case .available: ""
        case .deviceNotEligible: "This Mac doesn’t support Apple Intelligence. Your transcript is still available."
        case .appleIntelligenceNotEnabled: "Turn on Apple Intelligence in System Settings to generate summaries."
        case .modelNotReady: "Apple Intelligence isn’t ready yet. Try again when it finishes setting up."
        case .unavailable: "Apple Intelligence for summaries requires macOS 26 or later."
        }
    }
}

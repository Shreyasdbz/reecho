import AppKit
import ReechoCore
import SwiftUI

struct SummaryModelSettings: View {
    let summaries: StudioSummaries
    @State private var confirmRemoval = false
    @State private var removalError: String?

    private var installation: SummaryModelInstallation { summaries.fallback }
    private var exposesCleanup: Bool { DictationPipelinePreferences.exposesCleanup }
    private var downloadSize: String {
        (Double(installation.byteCount) / 1_000_000_000).formatted(.number.precision(.fractionLength(2))) + " GB"
    }

    var body: some View {
        Section {
            if summaries.appleAvailability == .available {
                Text("Apple Intelligence is ready and is preferred for summaries.")
            }
            switch installation.state {
            case .unsupported:
                Text("The downloadable model requires a Mac with Apple silicon running Reecho natively.")
            case .checking:
                ProgressView("Checking for a local summary model…")
            case .notInstalled, .failed:
                if exposesCleanup || summaries.appleAvailability != .available {
                    if summaries.appleAvailability == .appleIntelligenceNotEnabled {
                        Text("Enable Apple Intelligence in System Settings, or download a local model below.")
                            .foregroundStyle(.secondary)
                    }
                    Text(
                        exposesCleanup
                            ? "Use the downloaded model for Studio summaries and experimental dictation cleanup on this Mac."
                            : "Qwen2.5 1.5B summarizes on this Mac. Saved transcripts and summaries sync if your Studio library syncs."
                    )
                    .foregroundStyle(.secondary)
                    Button("Download Summary Model (\(downloadSize))") {
                        summaries.refreshAvailability()
                        guard exposesCleanup || summaries.appleAvailability != .available else { return }
                        Task { await installation.install() }
                    }
                    if case .failed(let message) = installation.state {
                        Text(message).foregroundStyle(.red)
                    }
                }
            case .installing(let progress):
                if let progress, progress.phase == .downloading {
                    ProgressView("Downloading summary model…", value: progress.fraction)
                } else {
                    ProgressView("Verifying summary model…")
                }
                Button("Cancel Download") { installation.cancel() }
            case .installed:
                LabeledContent("Downloaded model", value: "Qwen2.5 1.5B · \(downloadSize)")
            }
            if installation.hasFiles, !installation.isInstalling {
                Button(
                    installation.state == .installed ? "Delete Downloaded Model…" : "Delete Partial Download…",
                    role: .destructive
                ) {
                    confirmRemoval = true
                }
                .disabled(summaries.hasWork)
            }
            if let removalError { Text(removalError).foregroundStyle(.red) }
        } header: {
            Text("Studio Summaries")
                .settingAnchor(.summaryModel)
        }
        .onAppear { summaries.refreshAvailability() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            summaries.refreshAvailability()
        }
        .confirmationDialog("Delete the downloaded model?", isPresented: $confirmRemoval, titleVisibility: .visible) {
            Button("Delete Model", role: .destructive) {
                guard !summaries.hasWork else { return }
                do {
                    try installation.remove()
                    removalError = nil
                } catch {
                    removalError = "Couldn’t delete the downloaded model. Try again."
                }
            }
        } message: {
            Text("Already generated summaries will stay in your library.")
        }
    }
}

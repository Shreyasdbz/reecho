// InfoPages.swift
// The pages of the main window that inform rather than configure: Models,
// Privacy and About. The facts they show come from ReechoCore
// (`PrivacyFact`, `Acknowledgement`, `ProjectLinks`) and the engine host.

import AppKit
import ReechoCore
import SwiftUI

struct ModelsPage: View {
    let model: AppModel

    var body: some View {
        let status = model.healthFacts.engine
        PageScaffold(page: .models) {
            Card(title: "Speech model") {
                HStack(alignment: .top, spacing: Spacing.lg) {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(EngineHost.modelName).textStyle(TypeScale.heading)
                        Text("Runs entirely on this Mac with Core ML. Kept loaded so a dictation starts at once.")
                            .textStyle(TypeScale.callout, Palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Badge(text: "In use", color: Palette.accent, filled: true)
                }
                .padding(Spacing.lg)
                RowDivider()
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    StatusMark(kind: mark(status), text: status.description)
                    if case .preparing(let progress) = status, let progress, progress.phase == .downloading {
                        ProgressView(value: progress.fraction)
                    }
                    if case .failed = status {
                        Button(HealthFix.retryModel.title) { model.perform(.retryModel) }
                            .buttonStyle(.reechoPrimary)
                    }
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.md)
                RowDivider()
                SettingRow(title: "Size", detail: "Downloaded once, during setup.") {
                    Text(EngineHost.modelSize).textStyle(TypeScale.body, Palette.textSecondary)
                }
                RowDivider()
                SettingRow(title: "Source", detail: EngineHost.modelSource) {
                    Text("revision \(EngineHost.modelRevision)").textStyle(TypeScale.mono, Palette.textSecondary)
                }
                RowDivider()
                SettingRow(title: "Location", detail: EngineHost.modelDirectory.path) {
                    // The folder appears with the first download.
                    Button("Show in Finder") { NSWorkspace.shared.open(EngineHost.modelDirectory) }
                        .buttonStyle(.reechoSecondary)
                        .disabled(!FileManager.default.fileExists(atPath: EngineHost.modelDirectory.path))
                }
            }
            Card(title: "Attribution") {
                AcknowledgementRows()
            }
        }
    }

    private func mark(_ status: SpeechEngineStatus) -> StatusMark.Kind {
        switch status {
        case .ready: .good
        case .preparing: .working
        case .failed: .bad
        }
    }
}

/// Credits for the work Reecho uses, as its licences require.
struct AcknowledgementRows: View {
    var body: some View {
        ForEach(Acknowledgement.all) { item in
            if item != Acknowledgement.all.first { RowDivider() }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(alignment: .firstTextBaseline) {
                    Text(item.name).textStyle(TypeScale.bodyEmphasis)
                    Spacer()
                    Badge(text: item.licence)
                }
                Text(item.credit).textStyle(TypeScale.callout, Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                TextLink(title: item.link, url: item.link)
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
        }
    }
}

struct PrivacyPage: View {
    let model: AppModel

    var body: some View {
        PageScaffold(page: .privacy) {
            facts("Stored on this Mac", PrivacyFact.stored)
            facts("Never stored", PrivacyFact.neverStored)
            facts("What leaves this Mac", PrivacyFact.network)
            Card(title: "Your data") {
                SettingRow(
                    title: "Transcript history",
                    detail: "Kept \(model.history.retention.title.lowercased()). Change this or delete "
                        + "transcripts on the History page."
                ) {
                    Button("Open History") { model.mainPage = .history }.buttonStyle(.reechoSecondary)
                }
                RowDivider()
                SettingRow(title: "Privacy policy", detail: "The full text, kept with the source code.") {
                    TextLink(title: "Read the policy", url: ProjectLinks.privacyPolicy)
                }
            }
        }
    }

    private func facts(_ title: String, _ facts: [PrivacyFact]) -> some View {
        Card(title: title) {
            ForEach(facts) { fact in
                if fact != facts.first { RowDivider() }
                RowText(title: fact.title, detail: fact.detail)
            }
        }
    }
}

struct AboutPage: View {
    let model: AppModel

    var body: some View {
        PageScaffold(page: .about) {
            HStack(spacing: Spacing.lg) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: Layout.iconSize, height: Layout.iconSize)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Reecho").textStyle(TypeScale.display)
                    Text("Version \(Self.version)").textStyle(TypeScale.mono, Palette.textSecondary)
                        .textSelection(.enabled)
                    Text("Dictation that stays on your Mac.").textStyle(TypeScale.callout, Palette.textSecondary)
                }
            }
            Card(title: "Project") {
                SettingRow(title: "Licence", detail: "Reecho is open source. Use it, read it, change it.") {
                    TextLink(title: ProjectLinks.licenceName, url: ProjectLinks.licence)
                }
                RowDivider()
                SettingRow(title: "Source code", detail: "Everything Reecho does can be read there.") {
                    TextLink(title: "Repository", url: ProjectLinks.repository)
                }
                RowDivider()
                SettingRow(title: "Something wrong, or missing?", detail: "Issues are public; no account data is sent.")
                {
                    HStack(spacing: Spacing.lg) {
                        TextLink(title: "Open issues", url: ProjectLinks.issues)
                        TextLink(title: "Report one", url: ProjectLinks.newIssue)
                    }
                }
            }
            Card(title: "Acknowledgements") {
                AcknowledgementRows()
            }
        }
    }

    /// "0.1.0 (1)".
    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}

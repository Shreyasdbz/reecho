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
        SettingsForm {
            Section {
                LabeledContent(EngineHost.modelName) {
                    Text(status.description).foregroundStyle(isFailed(status) ? .red : .secondary)
                }
                if case .preparing(let progress) = status, let progress, progress.phase == .downloading {
                    ProgressView(value: progress.fraction)
                }
                if isFailed(status) {
                    Button(HealthFix.retryModel.title) { model.perform(.retryModel) }
                }
                LabeledContent("Size", value: EngineHost.modelSize)
                LabeledContent("Source", value: EngineHost.modelSource)
                LabeledContent("Revision", value: EngineHost.modelRevision)
                // The folder appears with the first download.
                Button("Show in Finder") { NSWorkspace.shared.open(EngineHost.modelDirectory) }
                    .disabled(!FileManager.default.fileExists(atPath: EngineHost.modelDirectory.path))
            } footer: {
                Text("Runs on this Mac.")
            }
            Section("Acknowledgements") {
                AcknowledgementRows()
            }
        }
    }

    private func isFailed(_ status: SpeechEngineStatus) -> Bool {
        if case .failed = status { true } else { false }
    }
}

/// Credits for the work Reecho uses, as its licences require.
struct AcknowledgementRows: View {
    var body: some View {
        ForEach(Acknowledgement.all) { item in
            VStack(alignment: .leading, spacing: Spacing.xs) {
                LabeledContent(item.name, value: item.licence)
                Text(item.credit).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                if let url = URL(string: item.link) {
                    Link(item.link, destination: url).font(.callout).foregroundStyle(.tint)
                }
            }
        }
    }
}

struct PrivacyPage: View {
    let model: AppModel

    var body: some View {
        SettingsForm {
            facts("Stored on This Mac", PrivacyFact.stored)
            facts("Never Stored", PrivacyFact.neverStored)
            facts("Network", PrivacyFact.network)
            Section {
                Button("Manage History…") { model.mainPage = .history }
                if let url = URL(string: ProjectLinks.privacyPolicy) {
                    Link("Privacy Policy", destination: url).foregroundStyle(.tint)
                }
            }
        }
    }

    private func facts(_ title: String, _ facts: [PrivacyFact]) -> some View {
        Section(title) {
            ForEach(facts) { fact in
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(fact.title)
                    Text(fact.detail).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
        }
    }
}

struct AboutPage: View {
    let model: AppModel

    var body: some View {
        SettingsForm {
            Section {
                HStack(spacing: Spacing.lg) {
                    Image(nsImage: NSApplication.shared.applicationIconImage)
                        .resizable()
                        .frame(width: Layout.iconSize, height: Layout.iconSize)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text("Reecho").font(.title2.weight(.semibold))
                        Text("Version \(Self.version)").foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
                .padding(.vertical, Spacing.xs)
            }
            Section {
                link(ProjectLinks.licenceName, ProjectLinks.licence)
                link("Source Code", ProjectLinks.repository)
                link("Report an Issue", ProjectLinks.newIssue)
            }
            Section("Acknowledgements") {
                AcknowledgementRows()
            }
        }
    }

    @ViewBuilder
    private func link(_ title: String, _ address: String) -> some View {
        if let url = URL(string: address) { Link(title, destination: url).foregroundStyle(.tint) }
    }

    /// "0.1.0 (1)".
    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}

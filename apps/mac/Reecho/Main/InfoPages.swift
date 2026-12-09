// InfoPages.swift
// The pages of the main window that inform rather than configure: Models,
// Privacy and About. The facts they show come from ReechoCore
// (`PrivacyFact`, `Acknowledgement`, `ProjectLinks`) and the engine host.

import AppKit
import ReechoCore
import SwiftUI

struct ModelsPage: View {
    let model: AppModel

    @State private var preview: SpeechProfile?

    var body: some View {
        let models = model.engineHost.models
        let selected = preview ?? models.preparing ?? models.active
        let size = EngineHost.size(of: selected)
        let status = model.healthFacts.engine
        SettingsForm(page: .models) {
            Section {
                LabeledContent("Active profile", value: models.active.title)
                    .settingAnchor(.activeProfile)
                Picker("Compare profiles", selection: Binding(get: { selected }, set: { preview = $0 })) {
                    ForEach(SpeechProfile.allCases, id: \.self) { profile in Text(profile.title).tag(profile) }
                }
                .pickerStyle(.segmented)
                .disabled(models.preparing != nil)
                .settingAnchor(.compareProfiles)
                Text(selected.detail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let pending = models.preparing, pending != models.active {
                    if models.waitingForIdle {
                        Text("\(pending.title) will take over when this recording finishes.")
                    } else if let progress = models.progress, progress.phase == .downloading {
                        ProgressView("Downloading \(pending.title)…", value: progress.fraction)
                    } else {
                        ProgressView("Preparing \(pending.title)…")
                    }
                } else if selected != models.active {
                    Button(
                        EngineHost.installed(selected)
                            ? "Use \(selected.title)" : "Download and Use \(selected.title) (\(size))"
                    ) {
                        Task { await models.prepare(selected) { !model.isAudioBusy } }
                    }
                    .disabled(model.isAudioBusy || model.isOnboardingOpen || models.preparing != nil)
                    if let error = models.switchError, error.profile == selected {
                        Text(error.message).foregroundStyle(.red).textSelection(.enabled)
                    } else if model.isAudioBusy {
                        Text("Finish the current recording or transcription to switch profiles.").foregroundStyle(
                            .secondary)
                    } else if model.isOnboardingOpen {
                        Text("Finish setup to switch profiles.").foregroundStyle(.secondary)
                    }
                } else {
                    if case .preparing(let progress?) = status, progress.phase == .downloading {
                        ProgressView(status.description, value: progress.fraction)
                    } else {
                        LabeledContent("Status") {
                            Text(status.description).foregroundStyle(isFailed(status) ? .red : .secondary)
                        }
                    }
                    if isFailed(status) {
                        Button(HealthFix.retryModel.title) { model.perform(.retryModel) }
                    }
                }
            } header: {
                Text("Speech Profiles")
            }

            SummaryModelSettings(summaries: model.studio.summaries)

            Section {
                SettingsDisclosure(title: "Model details", anchor: .modelDetails) {
                    LabeledContent("Model", value: selected.modelName)
                        .settingAnchor(.modelName)
                    LabeledContent("Model size", value: size)
                        .settingAnchor(.modelSize)
                    LabeledContent("Source", value: selected.repository)
                        .settingAnchor(.modelSource)
                    LabeledContent("Revision", value: String(selected.revision.prefix(8)))
                        .settingAnchor(.modelRevision)
                    Button("Show Models in Finder") { NSWorkspace.shared.open(EngineHost.modelDirectory) }
                        .disabled(!FileManager.default.fileExists(atPath: EngineHost.modelDirectory.path))
                        .settingAnchor(.showModelsInFinder)
                }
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
        SettingsForm(page: .privacy) {
            facts("Stored Data", PrivacyFact.stored)
                .settingAnchor(.storedData)
            facts("Never Stored", PrivacyFact.neverStored)
                .settingAnchor(.neverStored)
            facts("Insertion", [PrivacyFact.clipboard])
            facts("Network", PrivacyFact.network)
                .settingAnchor(.network)
            Section("Data Controls") {
                Button("Manage History…") { model.mainPage = .history }
                    .settingAnchor(.manageHistory)
                if let url = URL(string: ProjectLinks.privacyPolicy) {
                    Link("Privacy Policy", destination: url).foregroundStyle(.tint)
                        .settingAnchor(.privacyPolicy)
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

// Shows the dictation stages, their controls, and timings for the latest completed run.

import Foundation
import Observation
import ReechoCore
import SwiftUI

@MainActor
@Observable
final class DictationPipelinePreferences {
    #if DEBUG
        static let exposesCleanup = true
    #else
        static let exposesCleanup = false
    #endif

    private static let key = "dictation.disabledStages"
    private static let cleanupKey = "dictation.cleanupEnabled"
    private let defaults: UserDefaults
    private(set) var settings: DictationPipelineSettings
    private(set) var reports: [StageReport] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        settings = DictationPipelineSettings(
            disabledStageIDs: defaults.stringArray(forKey: Self.key) ?? [],
            cleanupEnabled: Self.exposesCleanup && defaults.bool(forKey: Self.cleanupKey))
    }

    func setEnabled(_ enabled: Bool, for step: DictationPipelineStep) {
        guard step.canDisable else { return }
        if step == .cleanup {
            guard Self.exposesCleanup else { return }
            defaults.set(enabled, forKey: Self.cleanupKey)
            settings = DictationPipelineSettings(
                disabledStageIDs: settings.disabledSteps.map(\.id), cleanupEnabled: enabled)
            return
        }
        var disabled = settings.disabledSteps
        if enabled { disabled.remove(step) } else { disabled.insert(step) }
        let ids = disabled.map(\.id).sorted()
        defaults.set(ids, forKey: Self.key)
        settings = DictationPipelineSettings(disabledStageIDs: ids, cleanupEnabled: settings.cleanupEnabled)
    }

    func show(_ reports: [StageReport]) {
        self.reports = reports
    }
}

struct DictationPipelinePage: View {
    let model: AppModel

    var body: some View {
        let preferences = model.pipelinePreferences
        let steps = DictationPipelineStep.visibleSteps(
            includeExperimentalCleanup: DictationPipelinePreferences.exposesCleanup)
        SettingsForm(page: .pipeline) {
            Section("Speech Model") {
                LabeledContent("Active Profile", value: model.engineHost.models.active.title)
                Button("Change Speech Profile…") { model.mainPage = .models }
            }
            Section {
                ForEach(steps) { step in
                    stageRow(step, preferences: preferences)
                        .settingAnchor(SettingsSearch.pipelineStage(step).id)
                }
            } header: {
                Text("Dictation Stages")
            } footer: {
                Text("Stages run in this order. These settings don’t change Studio transcription.")
            }
            .settingAnchor(.pipelineStages)

            Section {
                if preferences.reports.isEmpty {
                    Text("Dictate to see how long each stage takes.").foregroundStyle(.secondary)
                } else {
                    ForEach(steps) { step in
                        if let report = preferences.reports.first(where: { $0.stageID == step.id }) {
                            LabeledContent(step.title, value: timing(for: report))
                        }
                    }
                }
            } header: {
                Text("Latest Dictation Timings")
            } footer: {
                Text("These times measure processing stages only. They don’t include recording or inserting text.")
            }
            .settingAnchor(.pipelineTimings)
        }
    }

    @ViewBuilder
    private func stageRow(_ step: DictationPipelineStep, preferences: DictationPipelinePreferences) -> some View {
        if let detail = toggleDetail(for: step) {
            Toggle(
                isOn: Binding(
                    get: {
                        step == .cleanup
                            ? preferences.settings.cleanupEnabled
                            : !preferences.settings.disabledSteps.contains(step)
                    },
                    set: { preferences.setEnabled($0, for: step) })
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(step.title)
                    Text(detail)
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityLabel(step.title)
            .accessibilityHint(detail)
            .disabled(
                model.isAudioBusy || (step == .cleanup && preferences.settings.disabledSteps.contains(.formatting)))
            if step == .cleanup, model.studio.summaries.fallback.state == .notInstalled,
                !preferences.settings.disabledSteps.contains(.formatting)
            {
                Button("Open Models…") { model.mainPage = .models }
            }
        } else {
            LabeledContent(step.title, value: "Always On")
        }
    }

    private func toggleDetail(for step: DictationPipelineStep) -> String? {
        switch step {
        case .resample, .speech: nil
        case .trim: "Remove quiet audio at the start and end before recognizing speech."
        case .snippets: "Replace “Insert snippet…” cues with your saved text."
        case .formatting: "Apply punctuation and number rules, including App Formatting rules."
        case .cleanup:
            "Remove some repeated words in English dictation using the downloaded model on this Mac. Requires Format Text."
        case .dictionary: "Use your saved spellings and replacements in dictation."
        }
    }

    private func timing(for report: StageReport) -> String {
        let duration = report.duration.formatted(.units(allowed: [.seconds, .milliseconds], width: .abbreviated))
        switch report.outcome {
        case .completed: return duration
        case .skipped: return "Skipped"
        case .fellBack: return "Couldn’t Apply · \(duration)"
        }
    }
}

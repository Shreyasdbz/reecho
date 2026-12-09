// Shows the dictation stages, their controls, and timings for the latest completed run.

import Foundation
import Observation
import ReechoCore
import SwiftUI

@MainActor
@Observable
final class DictationPipelinePreferences {
    private static let key = "dictation.disabledStages"
    private let defaults: UserDefaults
    private(set) var settings: DictationPipelineSettings
    private(set) var reports: [StageReport] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        settings = DictationPipelineSettings(disabledStageIDs: defaults.stringArray(forKey: Self.key) ?? [])
    }

    func setEnabled(_ enabled: Bool, for step: DictationPipelineStep) {
        guard step.canDisable else { return }
        var disabled = settings.disabledSteps
        if enabled { disabled.remove(step) } else { disabled.insert(step) }
        let ids = disabled.map(\.id).sorted()
        defaults.set(ids, forKey: Self.key)
        settings = DictationPipelineSettings(disabledStageIDs: ids)
    }

    func show(_ reports: [StageReport]) {
        self.reports = reports
    }
}

struct DictationPipelinePage: View {
    let model: AppModel

    var body: some View {
        let preferences = model.pipelinePreferences
        SettingsForm(page: .pipeline) {
            Section("Speech Model") {
                LabeledContent("Active Profile", value: model.engineHost.models.active.title)
                Button("Change Speech Profile…") { model.mainPage = .models }
            }
            Section {
                ForEach(DictationPipelineStep.allCases) { step in
                    if step.canDisable {
                        Toggle(
                            step.title,
                            isOn: Binding(
                                get: { !preferences.settings.disabledSteps.contains(step) },
                                set: { preferences.setEnabled($0, for: step) })
                        )
                        .disabled(model.isAudioBusy)
                        .id(
                            step == .formatting
                                ? AnyHashable(SettingsSearch.Anchor.pipelineFormatText) : AnyHashable(step))
                    } else {
                        LabeledContent(step.title, value: "Always On")
                    }
                }
            } header: {
                Text("Dictation Stages")
            } footer: {
                Text("Stages run in this order. These settings don’t change Studio transcription.")
                Text("Turning off Format Text also turns off app-specific formatting rules.")
            }
            .settingAnchor(.pipelineStages)

            Section("Latest Dictation Timings") {
                if preferences.reports.isEmpty {
                    Text("Dictate to see how long each stage takes.").foregroundStyle(.secondary)
                } else {
                    ForEach(DictationPipelineStep.allCases) { step in
                        if let report = preferences.reports.first(where: { $0.stageID == step.id }) {
                            LabeledContent(step.title, value: timing(for: report))
                        }
                    }
                }
            }
            .settingAnchor(.pipelineTimings)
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

// SettingsView.swift
// The settings window: hotkey mode, double-press lock, language, sounds, pill
// visibility, history retention, launch at login and the microphone test, plus the way to setup and the
// acknowledgements. Controls only; each value's meaning is in ReechoCore.

import ReechoCore
import SwiftUI

struct SettingsView: View {
    let model: AppModel

    var body: some View {
        @Bindable var settings = model.settings
        @Bindable var history = model.history
        Form {
            Section("Dictation") {
                Picker("Dictation key", selection: $settings.hotkeyMode) {
                    ForEach(HotkeyMode.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Toggle("Double-press to lock", isOn: $settings.doublePressLocks)
                    .disabled(settings.hotkeyMode != .pushToTalk)
                LabeledContent("Keys", value: "\(settings.hotkeyConfiguration.triggerNames)  ·  Esc cancels")
                Picker("Language", selection: $history.languageOverride) {
                    Text("System Language").tag(String?.none)
                    ForEach(DictationLanguage.choices, id: \.code) { Text($0.title).tag(String?.some($0.code)) }
                }
                Toggle("Play sounds", isOn: $settings.soundsEnabled)
                Picker("Show pill", selection: $settings.pillVisibility) {
                    ForEach(PillVisibility.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            Section("Dictionary") {
                LabeledContent("Words") {
                    Button("Edit…") { model.windows.show(.dictionary, model: model) }
                }
            }
            Section("History") {
                Picker("Keep transcripts", selection: $history.retention) {
                    ForEach(HistoryRetention.choices, id: \.self) { Text($0.title).tag($0) }
                }
            }
            Section("General") {
                Toggle(
                    "Open Reecho at login",
                    isOn: Binding(get: { settings.launchesAtLogin }, set: { settings.setLaunchesAtLogin($0) }))
                if let error = settings.launchAtLoginError {
                    Text(error).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Microphone") {
                // The test transcribes, which would fetch the model before setup has said so.
                MicrophoneTest(check: model.microphoneCheck)
                    .disabled(!settings.onboarding.completed && model.onboarding.step < .model)
            }
            Section {
                HStack {
                    Button("Setup Guide…") { model.openOnboarding() }
                    Button("Acknowledgements…") { model.windows.show(.acknowledgements, model: model) }
                    Spacer()
                    Text("Reecho \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct MicrophoneTest: View {
    let check: MicrophoneCheck

    var body: some View {
        HStack {
            Button(check.isRecording ? "Stop Test" : "Test Microphone") { check.toggle() }
            if check.isRecording {
                ProgressView(value: Double(check.level)).frame(width: 140)
            }
        }
        if let message = check.message { Text(message).font(.callout) }
        if let transcript = check.transcript { Text(transcript).font(.callout).textSelection(.enabled) }
    }
}

/// Credits for the work Reecho uses, as its licences require.
struct AcknowledgementsView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(Acknowledgement.all) { item in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.name).font(.headline)
                        Spacer()
                        Text(item.licence).font(.caption).foregroundStyle(.secondary)
                    }
                    Text(item.credit).font(.callout).fixedSize(horizontal: false, vertical: true)
                    if let url = URL(string: item.link) {
                        Link(item.link, destination: url).font(.caption)
                    }
                }
            }
            Text("Reecho itself is open source under the Apache License 2.0.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}

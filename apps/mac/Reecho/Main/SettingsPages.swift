// SettingsPages.swift
// The pages of the main window that change settings: General, Keys and
// Sounds & Feedback. Standard form controls only; each value, its default
// and its stored form are in ReechoCore (`ReechoSettings`).

import ReechoCore
import SwiftUI

struct GeneralPage: View {
    let model: AppModel

    var body: some View {
        @Bindable var settings = model.settings
        @Bindable var history = model.history
        SettingsForm {
            Section {
                Toggle(
                    "Open at login",
                    isOn: Binding(get: { settings.launchesAtLogin }, set: { settings.setLaunchesAtLogin($0) }))
                Picker("Appearance", selection: $settings.values.appearance) {
                    ForEach(AppearanceChoice.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Show pill", selection: $settings.values.pillVisibility) {
                    ForEach(PillVisibility.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            } footer: {
                if let error = settings.launchAtLoginError { Text(error) }
            }
            Section {
                Picker("Formatting language", selection: $history.languageOverride) {
                    Text("System Language").tag(String?.none)
                    ForEach(DictationLanguage.choices, id: \.code) { Text($0.title).tag(String?.some($0.code)) }
                }
            } footer: {
                Text("Sets how numbers and punctuation are written. Speech is recognised in any supported language.")
            }
            Section("Microphone") {
                // The test transcribes, which would fetch the model before setup has said so.
                MicrophoneTest(check: model.microphoneCheck)
                    .disabled(!settings.onboarding.completed && model.onboarding.step < .model)
                    .onDisappear { model.microphoneCheck.cancel() }
            }
            Section {
                Button("Open Setup Guide…") { model.openOnboarding() }
            }
        }
    }
}

private struct MicrophoneTest: View {
    let check: MicrophoneCheck

    var body: some View {
        LabeledContent("Input level") {
            ProgressView(value: check.isRecording ? Double(check.level) : 0)
                .frame(width: Layout.controlWidth)
            Button(check.isRecording ? "Stop" : "Test") { check.toggle() }
        }
        if let message = check.message { Text(message).foregroundStyle(.secondary) }
        if let transcript = check.transcript { Text(transcript).textSelection(.enabled) }
    }
}

struct KeysPage: View {
    let model: AppModel

    var body: some View {
        @Bindable var settings = model.settings
        SettingsForm {
            Section {
                Picker("Dictation key", selection: $settings.values.dictationKey) {
                    ForEach(DictationKey.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Mode", selection: $settings.values.hotkeyMode) {
                    ForEach(HotkeyMode.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Toggle("Double-press to lock", isOn: $settings.values.doublePressLocks)
                    .disabled(settings.values.hotkeyMode != .pushToTalk)
            } footer: {
                Text(settings.values.dictationKey.detail)
            }
            Section {
                Picker("Paste last transcript", selection: pasteLastKey) {
                    ForEach(PasteLastKey.choices(for: settings.values.dictationKey), id: \.self) {
                        Text($0.title).tag($0)
                    }
                }
                LabeledContent("Cancel", value: "Esc")
            }
        }
    }

    /// Shows the shortcut in force, so a choice the dictation key has ruled out reads as the default.
    private var pasteLastKey: Binding<PasteLastKey> {
        Binding(
            get: { model.settings.values.effectivePasteLastKey },
            set: { model.settings.values.pasteLastKey = $0 })
    }
}

struct SoundsPage: View {
    let model: AppModel

    var body: some View {
        @Bindable var settings = model.settings
        SettingsForm {
            Section {
                Toggle("Play sounds", isOn: $settings.values.soundsEnabled)
                Slider(value: $settings.values.soundVolume, in: 0...1) {
                    Text("Volume")
                } minimumValueLabel: {
                    Image(systemName: "speaker.fill").accessibilityLabel("Quiet")
                } maximumValueLabel: {
                    Image(systemName: "speaker.wave.3.fill").accessibilityLabel("Loud")
                }
                .disabled(!settings.values.soundsEnabled)
                LabeledContent("Preview") {
                    ForEach(SoundCue.allCases, id: \.self) { cue in
                        Button(title(cue)) { model.preview(cue) }
                    }
                }
            }
            Section {
                Toggle("Haptic feedback", isOn: $settings.values.hapticsEnabled)
                LabeledContent("Preview") {
                    Button("Start") { model.preview(HapticPattern.levelChange) }
                    Button("Inserted") { model.preview(HapticPattern.alignment) }
                    Button("Error") { model.preview(HapticPattern.generic) }
                }
            } footer: {
                Text("Requires a Force Touch trackpad.")
            }
        }
    }

    private func title(_ cue: SoundCue) -> String {
        switch cue {
        case .start: "Start"
        case .stop: "Stop"
        case .error: "Error"
        case .cancel: "Cancel"
        }
    }
}

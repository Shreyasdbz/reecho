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
                    .disabled(
                        model.studio.isBusy || !model.controller.state.isResting
                            || (!settings.onboarding.completed && model.onboarding.step < .model)
                    )
                    .onDisappear { model.microphoneCheck.cancel() }
            }
            StudioLibrarySettings(location: model.libraryLocation, busy: model.isAudioBusy)
            LibraryDictionarySettings(dictionary: model.dictionary)
            UpdateSettings(
                updates: model.updates,
                isBusy: model.isOnboardingOpen || model.isAudioBusy)
            Section {
                Button("Open Setup Guide…") { model.openOnboarding() }
                    .disabled(model.isAudioBusy)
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
                .disabled(check.isBusy && !check.isRecording)
        }
        if let message = check.message { Text(message).foregroundStyle(.secondary) }
        if let transcript = check.transcript { Text(transcript).textSelection(.enabled) }
    }
}

struct KeysPage: View {
    let model: AppModel
    @State private var recording: ShortcutAction?

    var body: some View {
        @Bindable var settings = model.settings
        SettingsForm {
            Section {
                shortcutRow(.dictation, value: settings.dictationKeyLabel)
                Picker("Mode", selection: $settings.values.hotkeyMode) {
                    ForEach(HotkeyMode.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Toggle("Double-press to lock", isOn: $settings.values.doublePressLocks)
                    .disabled(settings.values.hotkeyMode != .pushToTalk)
            } footer: {
                if settings.values.dictationKey == nil {
                    Text("Use Control-Option on keyboards without an fn key.")
                }
            }
            Section {
                shortcutRow(
                    .pasteLast, value: settings.values.pasteLastKey?.displayName(keyLabels: settings.keyLabels) ?? "Off"
                )
                LabeledContent("Cancel dictation", value: "Esc")
                Button("Restore Defaults") { settings.values.restoreShortcutDefaults() }
                    .disabled(!model.controller.state.isResting)
            }
        }
        .sheet(item: $recording) { action in ShortcutRecordingSheet(model: model, action: action) }
    }

    private func shortcutRow(_ action: ShortcutAction, value: String) -> some View {
        LabeledContent(action.title) {
            Button(value) { recording = action }
                .accessibilityLabel(action.title)
                .accessibilityValue(value)
                .accessibilityHint("Record a new shortcut.")
                .disabled(!model.controller.state.isResting)
        }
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

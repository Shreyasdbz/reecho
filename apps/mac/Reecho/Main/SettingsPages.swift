// SettingsPages.swift
// The pages of the main window that change settings: General, Keys and
// Sounds & Feedback. Standard form controls only; each value, its default
// and its stored form are in ReechoCore (`ReechoSettings`).

import AVFoundation
import ReechoCore
import SwiftUI

struct GeneralPage: View {
    let model: AppModel
    @Environment(SettingsSearchNavigation.self) private var search
    @State private var findingSetting = false
    @State private var editingAppFormatting = false
    @State private var settingToOpen: SettingsSearch.Result?

    var body: some View {
        @Bindable var settings = model.settings
        @Bindable var history = model.history
        SettingsForm(page: .general) {
            Section {
                Button("Find a Setting…", systemImage: "magnifyingglass") { findingSetting = true }
                    .keyboardShortcut("f")
            }
            Section {
                Toggle(
                    "Open at login",
                    isOn: Binding(get: { settings.launchesAtLogin }, set: { settings.setLaunchesAtLogin($0) })
                )
                .settingAnchor(.openAtLogin)
            } header: {
                Text("Startup")
            } footer: {
                if let error = settings.launchAtLoginError { Text(error) }
            }
            Section {
                Picker(SettingsSearch.dictationPillTitle, selection: $settings.values.pillVisibility) {
                    ForEach(PillVisibility.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .settingAnchor(.recordingIndicator)
                Toggle("Stream dictation text", isOn: $settings.values.streamDictation)
                    .settingAnchor(.streamDictation)
                Picker("Formatting language", selection: $history.languageOverride) {
                    Text("System Language").tag(String?.none)
                    ForEach(DictationLanguage.choices, id: \.code) { Text($0.title).tag(String?.some($0.code)) }
                }
                .settingAnchor(.formattingLanguage)
                Button("App Formatting…") { editingAppFormatting = true }
                    .settingAnchor(.appFormatting)
            } header: {
                Text("Dictation")
            } footer: {
                Text(
                    "While Reecho processes dictation, the indicator can appear near the cursor instead of in its usual spot."
                )
                Text("Stream dictation text types words as they’re ready in supported apps.")
                Text("Formatting language sets how Reecho writes numbers and punctuation.")
            }
            Section {
                Toggle(
                    SettingsSearch.studioRecordingIndicatorTitle, isOn: $settings.values.studioRecordingIndicatorEnabled
                )
                .settingAnchor(.studioRecordingIndicator)
                Toggle("Meeting overlay", isOn: $settings.values.meetingOverlayEnabled)
                    .settingAnchor(.meetingOverlay)
                if settings.values.overlayPositions.hasCustomPositions {
                    Button("Reset Overlay Position") { model.resetOverlayPosition() }
                }
                Toggle("Automatic summaries", isOn: $settings.values.automaticSummaries)
                    .settingAnchor(.automaticSummaries)
            } header: {
                Text("Studio")
            } footer: {
                Text(
                    "The Studio recording indicator appears at the screen edge during memos and meetings. Meeting overlay replaces it with a movable bar showing elapsed time, live transcript, and controls."
                )
                Text("Summarize new transcripts only when an on-device model is already available.")
            }
            StudioSpeechSettings(settings: settings)
            Section("Microphone") {
                // The test transcribes, which would fetch the model before setup has said so.
                MicrophoneTest(check: model.microphoneCheck)
                    .disabled(
                        model.studio.isBusy || !model.controller.state.isResting
                            || (!settings.onboarding.completed && model.onboarding.step < .model)
                    )
                    .onDisappear { model.microphoneCheck.cancel() }
                    .settingAnchor(.testMicrophone)
            }
            UpdateSettings(
                updates: model.updates,
                isBusy: model.isOnboardingOpen || model.isAudioBusy
            )
            .settingAnchor(.softwareUpdates)
        }
        .sheet(isPresented: $editingAppFormatting, onDismiss: openSelectedSetting) {
            AppFormattingSheet(
                formatting: model.appFormatting,
                isFormatTextEnabled: !model.pipelinePreferences.settings.disabledSteps.contains(.formatting)
            ) {
                settingToOpen = SettingsSearch.formatText
                editingAppFormatting = false
            }
        }
        .sheet(
            isPresented: $findingSetting,
            onDismiss: openSelectedSetting,
            content: {
                FindSettingView { settingToOpen = $0 }
            }
        )
    }

    private func openSelectedSetting() {
        guard let result = settingToOpen else { return }
        settingToOpen = nil
        search.reveal(result)
        if model.mainPage != result.page { model.mainPage = result.page }
    }
}

private struct StudioSpeechSettings: View {
    @Bindable var settings: AppSettings
    @State private var voices: [AVSpeechSynthesisVoice] = []

    var body: some View {
        Section {
            Picker("Voice", selection: voiceChoice) {
                Text("System Voice").tag(String?.none)
                ForEach(voices, id: \.identifier) { voice in
                    let language = Locale.current.localizedString(forIdentifier: voice.language) ?? voice.language
                    Text("\(voice.name) (\(language))").tag(Optional(voice.identifier))
                }
            }
            Picker("Speaking rate", selection: $settings.values.studioSpeechRate) {
                ForEach(StudioSpeechRate.allCases, id: \.self) { rate in
                    Text(rate.rawValue).tag(rate)
                }
            }
            Toggle("Read speaker names", isOn: $settings.values.studioSpeechSpeakers)
        } header: {
            Text("Read Aloud")
        } footer: {
            Text(
                "Studio uses installed system voices. Reecho doesn’t download voices or send text to a speech service.")
        }
        .onAppear { voices = StudioReadAloud.voices }
        .onReceive(NotificationCenter.default.publisher(for: AVSpeechSynthesizer.availableVoicesDidChangeNotification))
        { _ in
            voices = StudioReadAloud.voices
        }
    }

    private var voiceChoice: Binding<String?> {
        Binding {
            voices.first { $0.identifier == settings.values.studioSpeechVoice }?.identifier
        } set: {
            settings.values.studioSpeechVoice = $0
        }
    }
}

private struct MicrophoneTest: View {
    let check: MicrophoneCheck

    var body: some View {
        LabeledContent("Input level") {
            ProgressView(value: check.isRecording ? Double(check.level) : 0)
                .frame(width: Layout.controlWidth)
            Button(check.isRecording ? "Stop Test" : "Test Microphone") { check.toggle() }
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
        SettingsForm(page: .keys) {
            Section {
                shortcutRow(.dictation, value: settings.dictationKeyLabel)
                    .settingAnchor(.dictationKey)
                Picker("Dictation mode", selection: $settings.values.hotkeyMode) {
                    ForEach(HotkeyMode.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .settingAnchor(.dictationMode)
                Toggle("Double-press to lock", isOn: $settings.values.doublePressLocks)
                    .disabled(settings.values.hotkeyMode != .pushToTalk)
                    .settingAnchor(.doublePress)
            } header: {
                Text("Dictation")
            } footer: {
                if settings.values.dictationKey == nil {
                    Text("Use Control-Option on keyboards without an fn key.")
                }
            }
            Section("Other Shortcuts") {
                shortcutRow(
                    .pasteLast, value: settings.values.pasteLastKey?.displayName(keyLabels: settings.keyLabels) ?? "Off"
                )
                .settingAnchor(.pasteLast)
                LabeledContent("Cancel dictation", value: "Esc")
                    .settingAnchor(.cancelDictation)
                Button("Restore Defaults") { settings.values.restoreShortcutDefaults() }
                    .disabled(!model.controller.state.isResting)
                    .settingAnchor(.restoreShortcuts)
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
        SettingsForm(page: .sounds) {
            Section("Sounds") {
                Toggle("Play sounds", isOn: $settings.values.soundsEnabled)
                    .settingAnchor(.playSounds)
                Slider(value: $settings.values.soundVolume, in: 0...1) {
                    Text("Volume")
                } minimumValueLabel: {
                    Image(systemName: "speaker.fill").accessibilityLabel("Quiet")
                } maximumValueLabel: {
                    Image(systemName: "speaker.wave.3.fill").accessibilityLabel("Loud")
                }
                .disabled(!settings.values.soundsEnabled)
                .settingAnchor(.volume)
                LabeledContent("Preview Sounds") {
                    ForEach(SoundCue.allCases, id: \.self) { cue in
                        Button(title(cue)) { model.preview(cue) }
                    }
                }
                .settingAnchor(.previewSounds)
            }
            Section {
                Toggle("Haptic feedback", isOn: $settings.values.hapticsEnabled)
                    .settingAnchor(.hapticFeedback)
                LabeledContent("Preview Haptics") {
                    Button("Start") { model.preview(HapticPattern.levelChange) }
                    Button("Inserted") { model.preview(HapticPattern.alignment) }
                    Button("Error") { model.preview(HapticPattern.generic) }
                }
                .settingAnchor(.previewHaptics)
            } header: {
                Text("Trackpad")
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

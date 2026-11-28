// SettingsPages.swift
// The pages of the main window that change settings: General, Keys and
// Sounds & Feedback. Controls only; each value, its default and its stored
// form are in ReechoCore (`ReechoSettings`).

import ReechoCore
import SwiftUI

struct GeneralPage: View {
    let model: AppModel

    var body: some View {
        @Bindable var settings = model.settings
        @Bindable var history = model.history
        PageScaffold(page: .general) {
            Card(title: "Startup") {
                SettingRow(
                    title: "Open Reecho at login",
                    detail: settings.launchAtLoginError ?? "Reecho waits in the menu bar, ready for the dictation key."
                ) {
                    Toggle(
                        "Open Reecho at login",
                        isOn: Binding(get: { settings.launchesAtLogin }, set: { settings.setLaunchesAtLogin($0) })
                    )
                    .toggleStyle(.switch).labelsHidden()
                }
            }
            Card(title: "Appearance") {
                SettingRow(title: "Appearance", detail: "Applies to Reecho's windows. The pill is always dark.") {
                    Picker("Appearance", selection: $settings.values.appearance) {
                        ForEach(AppearanceChoice.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                }
            }
            Card(title: "Language") {
                SettingRow(
                    title: "Formatting language",
                    detail: "Decides how numbers, punctuation and spacing are written. Speech is recognised in "
                        + "any supported language without choosing."
                ) {
                    Picker("Formatting language", selection: $history.languageOverride) {
                        Text("System Language").tag(String?.none)
                        ForEach(DictationLanguage.choices, id: \.code) { Text($0.title).tag(String?.some($0.code)) }
                    }
                    .labelsHidden().fixedSize()
                }
            }
            Card(title: "Microphone") {
                // The test transcribes, which would fetch the model before setup has said so.
                MicrophoneTest(check: model.microphoneCheck)
                    .disabled(!settings.onboarding.completed && model.onboarding.step < .model)
                    .onDisappear { model.microphoneCheck.cancel() }
            }
            Card(title: "Setup") {
                SettingRow(title: "Setup guide", detail: "Permissions, the speech model and a practice dictation.") {
                    Button("Open Setup Guide…") { model.openOnboarding() }.buttonStyle(.reechoSecondary)
                }
            }
        }
    }
}

private struct MicrophoneTest: View {
    let check: MicrophoneCheck

    var body: some View {
        SettingRow(
            title: "Test the microphone",
            detail: "Records from the default input, transcribes it on this Mac and shows what was heard."
        ) {
            HStack(spacing: Spacing.md) {
                if check.isRecording {
                    ProgressView(value: Double(check.level)).frame(width: Spacing.xxxl * 2)
                        .accessibilityLabel("Input level")
                }
                Button(check.isRecording ? "Stop Test" : "Test Microphone") { check.toggle() }
                    .buttonStyle(.reechoSecondary)
            }
        }
        if check.message != nil || check.transcript != nil {
            RowDivider()
            VStack(alignment: .leading, spacing: Spacing.xs) {
                if let message = check.message { Text(message).textStyle(TypeScale.callout, Palette.textSecondary) }
                if let transcript = check.transcript {
                    Text(transcript).textStyle(TypeScale.body).textSelection(.enabled)
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
        }
    }
}

struct KeysPage: View {
    let model: AppModel

    var body: some View {
        @Bindable var settings = model.settings
        PageScaffold(page: .keys) {
            Card(title: "Dictation key") {
                ForEach(DictationKey.allCases, id: \.self) { key in
                    if key != DictationKey.allCases.first { RowDivider() }
                    ChoiceRow(
                        selected: settings.values.dictationKey == key, detail: key.detail,
                        select: { settings.values.dictationKey = key }
                    ) {
                        KeyCaps(keys: key.title)
                    }
                }
            }
            Card(title: "Mode") {
                ForEach(HotkeyMode.allCases, id: \.self) { mode in
                    if mode != HotkeyMode.allCases.first { RowDivider() }
                    ChoiceRow(
                        selected: settings.values.hotkeyMode == mode, detail: detail(mode),
                        select: { settings.values.hotkeyMode = mode }
                    ) {
                        Text(mode.title).textStyle(TypeScale.bodyEmphasis)
                    }
                }
                // SLOT (issue #21): the double-press lock setting goes here, as another row of this card.
            }
            Card(title: "Other keys") {
                SettingRow(
                    title: "Paste last transcript",
                    detail: "Inserts the most recent dictation again, wherever the cursor is."
                ) {
                    Picker("Paste last transcript", selection: pasteLastKey) {
                        ForEach(PasteLastKey.choices(for: settings.values.dictationKey), id: \.self) {
                            Text($0.title).tag($0)
                        }
                    }
                    .labelsHidden().fixedSize()
                }
                RowDivider()
                SettingRow(title: "Cancel a dictation", detail: "While recording. The key is fixed.") {
                    KeyCaps(keys: "Esc")
                }
            }
        }
    }

    /// Shows the shortcut in force, so a choice the dictation key has ruled out reads as the default.
    private var pasteLastKey: Binding<PasteLastKey> {
        Binding(
            get: { model.settings.values.effectivePasteLastKey },
            set: { model.settings.values.pasteLastKey = $0 })
    }

    private func detail(_ mode: HotkeyMode) -> String {
        switch mode {
        case .pushToTalk: "Hold the key while you speak; let go to insert the text."
        case .toggle: "Press once to start and once more to stop, with your hands free in between."
        }
    }
}

/// One of several exclusive choices: a radio mark, a label and a line of explanation.
private struct ChoiceRow<Label: View>: View {
    let selected: Bool
    let detail: String
    let select: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        Button(action: select) {
            HStack(spacing: Spacing.md) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.token(TypeScale.title))
                    .foregroundStyle(Color(selected ? Palette.accent : Palette.textTertiary))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    label
                    Text(detail).textStyle(TypeScale.callout, Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct SoundsPage: View {
    let model: AppModel

    var body: some View {
        @Bindable var settings = model.settings
        PageScaffold(page: .sounds) {
            Card(title: "Sounds") {
                SettingRow(
                    title: "Play sounds", detail: "A short cue when a dictation starts, ends, is cancelled or fails."
                ) {
                    Toggle("Play sounds", isOn: $settings.values.soundsEnabled).toggleStyle(.switch).labelsHidden()
                }
                RowDivider()
                SettingRow(title: "Volume", detail: "Relative to the Mac's own volume.") {
                    HStack(spacing: Spacing.sm) {
                        Image(systemName: "speaker.fill").foregroundStyle(Color(Palette.textTertiary))
                        Slider(value: $settings.values.soundVolume, in: 0...1)
                            .frame(width: Spacing.xxxl * 3)
                            .accessibilityLabel("Volume")
                        Image(systemName: "speaker.wave.3.fill").foregroundStyle(Color(Palette.textTertiary))
                    }
                    .font(.token(TypeScale.caption))
                    .disabled(!settings.values.soundsEnabled)
                }
                RowDivider()
                SettingRow(title: "Listen", detail: "Each cue at the volume above.") {
                    HStack(spacing: Spacing.sm) {
                        ForEach(SoundCue.allCases, id: \.self) { cue in
                            Button(title(cue)) { model.preview(cue) }.buttonStyle(.reechoSecondary)
                        }
                    }
                }
            }
            Card(title: "Haptics") {
                SettingRow(
                    title: "Haptic feedback",
                    detail: "A tap on a Force Touch trackpad when a dictation starts, stops, is inserted or "
                        + "fails. Felt only while a finger rests on the trackpad."
                ) {
                    Toggle("Haptic feedback", isOn: $settings.values.hapticsEnabled).toggleStyle(.switch)
                        .labelsHidden()
                }
                RowDivider()
                SettingRow(title: "Feel", detail: "Rest a finger on the trackpad and click a button.") {
                    HStack(spacing: Spacing.sm) {
                        Button("Start / Stop") { model.preview(HapticPattern.levelChange) }
                        Button("Inserted") { model.preview(HapticPattern.alignment) }
                        Button("Failed") { model.preview(HapticPattern.generic) }
                    }
                    .buttonStyle(.reechoSecondary)
                }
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

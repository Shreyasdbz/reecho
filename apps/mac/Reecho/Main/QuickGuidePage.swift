// Practice the configured shortcut with the same insertion and history behavior as any other app.

import ReechoCore
import SwiftUI

struct QuickGuidePage: View {
    let model: AppModel
    @State private var draft = ""
    @FocusState private var practiceFocused: Bool

    var body: some View {
        let hotkey = model.settings.hotkeyConfiguration
        SettingsForm {
            Section {
                if let issue = model.healthIssues.first(where: \.isBlocking) {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Label(issue.title, systemImage: "exclamationmark.circle")
                        Text(issue.detail).foregroundStyle(.secondary)
                        if let fix = issue.fix {
                            Button(fix.title) { model.perform(fix) }
                        }
                    }
                } else {
                    Text(
                        OnboardingFlow.tryItPrompt(
                            facts: OnboardingFacts(health: model.healthFacts), hotkey: model.settings.dictationKeyLabel,
                            mode: hotkey.mode))
                }
                TextField(
                    "Practice field", text: $draft, prompt: Text("Try saying “Call Sam on Tuesday.”"), axis: .vertical
                )
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .lineLimit(3...5)
                .focused($practiceFocused)
            } header: {
                HStack {
                    Text("Practice dictation")
                    Spacer()
                    Button("Clear Field") {
                        draft = ""
                        practiceFocused = true
                    }
                    .buttonStyle(.link)
                    .disabled(draft.isEmpty)
                }
            } footer: {
                Text(historyNote)
            }

            Section {
                LabeledContent("Dictate", value: model.settings.dictationKeyLabel)
                if hotkey.mode == .pushToTalk && hotkey.doublePressLocks {
                    LabeledContent("Record hands-free", value: "Double-press the dictation shortcut")
                }
                LabeledContent("Cancel recording", value: "Esc")
                if let shortcut = hotkey.pasteLast {
                    LabeledContent(
                        "Paste last transcript", value: shortcut.displayName(keyLabels: model.settings.keyLabels))
                }
                Button("Change Shortcuts") { model.mainPage = .keys }
            } header: {
                Text("In other apps")
            } footer: {
                Text("Click in a message or document, then use the same dictation shortcut.")
            }

            Section {
                Button("Open Setup Guide…") { model.openOnboarding() }
                    .disabled(model.isAudioBusy)
            }
        }
        .defaultFocus($practiceFocused, true)
    }

    private var historyNote: String {
        if model.history.openError != nil { return "History is unavailable on disk." }
        switch model.history.retention {
        case .nothing: return "Practice dictations are removed from History after insertion."
        case .days: return "History keeps practice dictations for \(model.history.retention.title)."
        case .forever: return "History keeps practice dictations until you delete them."
        }
    }
}

struct QuickGuideTour: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var step = QuickGuideStep.dictation

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            HStack {
                Text("Quick Guide").font(.headline)
                Spacer()
                Text("Step \(step.rawValue) of \(QuickGuideStep.allCases.count)")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                Text(title).font(.title2).accessibilityAddTraits(.isHeader)
                Text(detail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading)
            Divider()
            HStack {
                Button("Skip Tour") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if let previous = step.previous {
                    Button("Back") { step = previous }
                }
                Button(step.next == nil ? "Open Studio" : "Continue") {
                    if let next = step.next {
                        step = next
                    } else {
                        model.mainPage = .studio
                        dismiss()
                    }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Spacing.xl)
        .frame(width: 430)
    }

    private var title: String {
        switch step {
        case .dictation: "Speak where you type"
        case .history: "Find your recent dictation"
        case .studio: "Record in Studio"
        }
    }

    private var detail: String {
        switch step {
        case .dictation:
            let key = model.settings.dictationKeyLabel
            switch model.settings.hotkeyConfiguration.mode {
            case .pushToTalk: return "Click in any text field. Hold \(key), speak, then release to insert your words."
            case .toggle:
                return "Click in any text field. Press \(key), speak, then press it again to insert your words."
            }
        case .history:
            return
                "Find and copy earlier dictations in History. To set how long they’re saved, open More (…) and choose Keep."
        case .studio:
            return
                "Open Studio to record a quick voice memo or take meeting notes. Recordings and transcripts stay in your chosen library."
        }
    }

    private var symbol: String {
        switch step {
        case .dictation: "waveform"
        case .history: "clock"
        case .studio: "record.circle"
        }
    }
}

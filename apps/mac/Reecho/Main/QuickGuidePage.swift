// A practice field and shortcuts to the places users need after their first dictation.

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
                TextField("Practice field", text: $draft, prompt: Text("Dictate here"), axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .lineLimit(3...5)
                    .focused($practiceFocused)
                Button("Clear Practice Field") { draft = "" }
                    .disabled(draft.isEmpty)
            } header: {
                Text("Try a dictation")
            } footer: {
                Text("Try saying “Can we move tomorrow’s call to ten?” Practice follows your History settings.")
            }

            Section("Use Reecho in another app") {
                Text("Click where you want to write in Notes, Mail, or another app. Use the same shortcut there.")
                LabeledContent("Cancel a recording", value: "Esc")
                if let shortcut = hotkey.pasteLast {
                    LabeledContent(
                        "Paste the last transcript", value: shortcut.displayName(keyLabels: model.settings.keyLabels))
                } else {
                    Text("Use Paste Last Transcript in the menu bar to reuse what you just said.")
                }
            }
            Section("Make it yours") {
                guideLink(.keys, detail: "Change the shortcut or switch between Hold to Talk and Toggle.")
                guideLink(.dictionary, detail: "Add names, product terms, and spellings you use often.")
                guideLink(.studio, detail: "Keep a voice recording alongside its transcript.")
                guideLink(.history, detail: "Find and copy a transcript, even if it couldn’t be inserted.")
            }
        }
        .defaultFocus($practiceFocused, true)
    }

    private func guideLink(_ page: MainPage, detail: String) -> some View {
        LabeledContent {
            Button("Open \(page.title)") { model.mainPage = page }
        } label: {
            Text(page.title)
            Text(detail).foregroundStyle(.secondary)
        }
    }
}

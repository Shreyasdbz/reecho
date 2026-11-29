// MenuContent.swift
// The menu shown from the menu bar icon, a standard menu: what Reecho is
// doing, anything that is wrong with its fix, the last transcript, the main
// window and quit. The words come from ReechoCore (MenuStatus, HealthIssue).

import ReechoCore
import SwiftUI

struct MenuContent: View {
    let model: AppModel

    var body: some View {
        let issues = model.healthIssues
        if model.studio.isRecording {
            Button("Stop and Save Voice Memo") { model.studio.stop() }
        } else if model.studio.isBusy {
            Text("Studio is working…")
        } else {
            Text(
                MenuStatus.line(
                    state: model.controller.state, health: issues, hotkey: model.settings.hotkeyConfiguration,
                    handsFree: model.isDictationHandsFree, keyLabels: model.settings.keyLabels))
        }
        ForEach(issues.indices, id: \.self) { index in
            let issue = issues[index]
            if case .modelPreparing = issue {
                Text(model.healthFacts.engine.description)
            } else {
                Divider()
                Text(issue.title)
                if issue.fix == .openAccessibilitySettings { Text(issue.detail) }
                if let fix = issue.fix {
                    Button(fix.title) { model.perform(fix) }
                }
            }
        }
        Divider()
        if let transcript = model.history.history.lastTranscript {
            Button("Paste Last Transcript") { model.pasteLast() }
            Button("Copy Last Transcript") { model.history.copy(transcript) }
            Divider()
        }
        Button("Open Reecho") { model.openMain() }
            .keyboardShortcut("o")
        Button("Check for Updates…") { model.updates.checkNow() }
            .disabled(!model.updates.canCheck || model.isOnboardingOpen || model.isAudioBusy)
        Button("Quick Guide") { model.openMain(.guide) }
        Button("Studio") { model.openMain(.studio) }
        Button("History") { model.openMain(.history) }
        Button("Settings…") { model.openMain(.general) }
            .keyboardShortcut(",")
        #if DEBUG
            Menu("Debug: Insert Sample Text in 3 s") {
                ForEach(InsertionSample.allCases, id: \.self) { sample in
                    Button(sample.title) { model.insertion.debug?.insert(sample, after: .seconds(3)) }
                }
            }
        #endif
        Divider()
        Button("Quit Reecho") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}

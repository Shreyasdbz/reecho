// MenuContent.swift
// The menu shown from the menu bar icon: what Reecho is doing, anything that
// is wrong with its fix, the speech engine, the last transcript, history,
// settings and quit. The words come from ReechoCore (MenuStatus, HealthIssue).

import ReechoCore
import SwiftUI

struct MenuContent: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let issues = model.healthIssues
        Text(
            MenuStatus.line(
                state: model.controller.state, health: issues, hotkey: model.settings.hotkeyConfiguration,
                handsFree: model.isDictationHandsFree))
        Text(model.healthFacts.engine.description)
        ForEach(issues.indices, id: \.self) { index in
            let issue = issues[index]
            if case .modelPreparing = issue {
                EmptyView()
            } else {
                Divider()
                Text(issue.title)
                Text(issue.detail).font(.caption)
                if let fix = issue.fix {
                    Button(fix.title) { model.perform(fix) }
                }
            }
        }
        Divider()
        if let transcript = model.history.history.lastTranscript {
            Button("Paste Last Transcript") { model.pasteLast() }
                .keyboardShortcut("v", modifiers: [.control, .command])
            Button("Copy Last Transcript") { model.history.copy(transcript) }
        }
        Button("History…") {
            openWindow(id: HistoryWindow.windowID)
            // The app has no Dock icon; without this the window opens behind the frontmost app.
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
        Divider()
        Button("Settings…") { model.openSettings() }
            .keyboardShortcut(",")
        Button("Setup Guide…") { model.openOnboarding() }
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

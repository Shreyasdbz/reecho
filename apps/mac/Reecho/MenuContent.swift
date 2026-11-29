// MenuContent.swift
// The menu shown from the menu bar icon: recording controls and recovery.

import ReechoCore
import SwiftUI

struct MenuContent: View {
    let model: AppModel
    @AppStorage("studio.detectSpeakersInMemos") private var detectSpeakers = false

    var body: some View {
        let state = model.controller.state
        let issue = model.studio.isBusy ? nil : MenuStatus.recoveryIssue(state: state, health: model.healthIssues)
        let needsHelp = if case .failed = state { !model.studio.isBusy } else { false }
        if let issue, let fix = issue.fix {
            Button {
                model.perform(fix)
            } label: {
                Label(issue.title, systemImage: "exclamationmark.triangle")
            }
            .accessibilityHint(fix.title)
        } else if needsHelp {
            Button("Dictation Help…") { model.openMain(.guide) }
        }
        switch MenuStatus.studioControls(
            recording: model.studio.isRecordingOrPaused, busy: model.studio.isBusy,
            canStart: model.canStartStudioFromMenu
        ) {
        case .start(let enabled):
            if issue != nil || needsHelp {
                Menu("Record") {
                    startActions(enabled: enabled)
                }
                .disabled(!enabled)
            } else {
                startActions(enabled: enabled)
            }
        case .stop:
            if model.studio.isPaused {
                Button("Resume Recording") { model.studio.resume() }
            } else {
                Button("Pause Recording") { model.studio.pause() }
            }
            Button("Stop and Save Recording") { model.studio.stop() }
        case .busy:
            EmptyView()
        }
        Button("Open Reecho") { model.openMain() }
            .keyboardShortcut("o")
        Divider()
        Button("Quit Reecho") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    @ViewBuilder
    private func startActions(enabled: Bool) -> some View {
        Button("Start Memo") {
            model.startMemoFromMenu(speakers: detectSpeakers)
        }
        .disabled(!enabled)
        Button("Start Meeting…") { model.openMeetingSetup() }
            .disabled(!enabled)
    }
}

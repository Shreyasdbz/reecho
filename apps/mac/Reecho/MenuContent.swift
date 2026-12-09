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
        let permissionFix =
            model.studio.isBusy ? nil : MenuStatus.permissionRecovery(state: state, health: model.healthIssues)
        let needsHelp = if case .failed = state { !model.studio.isBusy } else { false }
        let nestedRecovery = issue?.fix == permissionFix ? nil : issue
        let showsHelp = needsHelp && permissionFix == nil
        let history = model.history.history
        let _ = history.revision
        if let permissionFix {
            Button(permissionFix.title) { model.perform(permissionFix) }
            Divider()
        }
        switch MenuStatus.studioControls(
            recording: model.studio.isRecordingOrPaused, busy: model.studio.isBusy,
            canStart: model.canStartStudioFromMenu
        ) {
        case .start(let enabled):
            Menu("Record in Studio") {
                if let issue = nestedRecovery, let fix = issue.fix {
                    Button {
                        model.perform(fix)
                    } label: {
                        Label(issue.title, systemImage: "exclamationmark.triangle")
                    }
                    .accessibilityHint(fix.title)
                    Divider()
                } else if showsHelp {
                    Button("Dictation Help…") { model.openMain(.guide) }
                    Divider()
                }
                startActions(enabled: enabled)
            }
            .disabled(!enabled && nestedRecovery == nil && !showsHelp)
        case .stop:
            Menu("Recording") {
                if model.studio.isPaused {
                    Button("Resume Recording") { model.studio.resume() }
                } else if !model.studio.isScreenRecording {
                    Button("Pause Recording") { model.studio.pause() }
                }
                Button("Stop and Save Recording") { model.studio.stop() }
            }
        case .busy:
            EmptyView()
        }
        Button("Copy Last Dictation") {
            if let text = history.lastTranscript { Clipboard.copy(text) }
        }
        .disabled(history.lastTranscript == nil)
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

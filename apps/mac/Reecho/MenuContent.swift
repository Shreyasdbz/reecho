// MenuContent.swift
// The menu shown from the menu bar icon, a standard menu: what Reecho is
// doing, recovery actions, recording controls, and the last transcript.

import ReechoCore
import SwiftUI

struct MenuContent: View {
    let model: AppModel
    @AppStorage("studio.detectSpeakersInMemos") private var detectSpeakers = false

    var body: some View {
        let issues = model.healthIssues
        let state = model.controller.state
        let recent = model.history.history.recentTranscript
        let preview = recent.flatMap { MenuStatus.recentPreview($0.text) }
        let headlineIssue = model.studio.isBusy ? nil : MenuStatus.headlineIssue(state: state, health: issues)
        Section {
            if !model.studio.isBusy {
                Text(
                    MenuStatus.line(
                        state: state, health: issues, hotkey: model.settings.hotkeyConfiguration,
                        handsFree: model.isDictationHandsFree, keyLabels: model.settings.keyLabels))
            }
            ForEach(issues.indices, id: \.self) { index in
                let issue = issues[index]
                if issue != headlineIssue { Text(issue.title) }
                if issue.fix == .openAccessibilitySettings { Text(issue.detail) }
                if let fix = issue.fix {
                    Button(fix.title) { model.perform(fix) }
                }
            }
        }
        Section {
            switch MenuStatus.studioControls(
                recording: model.studio.isRecording, busy: model.studio.isBusy,
                canStart: model.canStartStudioFromMenu
            ) {
            case .start(let enabled):
                Button("Start Memo") {
                    model.startMemoFromMenu(speakers: detectSpeakers)
                }
                .disabled(!enabled)
                Button("Start Meeting…") { model.openMeetingSetup() }
                    .disabled(!enabled)
            case .stop:
                Button("Stop and Save Recording") { model.studio.stop() }
            case .busy:
                Text(studioActivity)
            }
        }
        if let recent {
            Section("Recent Dictation") {
                if let preview {
                    if recent.appearsInHistory {
                        Button {
                            model.openMain(.history)
                        } label: {
                            Label("“\(preview)”", systemImage: "clock")
                        }
                        .accessibilityLabel("Open History: \(preview)")
                    } else {
                        Text("“\(preview)”")
                    }
                }
                Button("Copy Last Transcript") { model.history.copy(recent.text) }
                Button("Paste Last Transcript") { model.pasteLast() }
                    .disabled(model.isAudioBusy)
            }
        }
        Button("Open Reecho") { model.openMain() }
            .keyboardShortcut("o")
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

    private var studioActivity: String {
        switch model.studio.phase {
        case .importing: "Importing meeting audio…"
        case .choosingApp: "Choosing call app…"
        case .preparing: "Opening microphone…"
        case .saving: "Saving recording…"
        case .transcribing: "Transcribing recording…"
        case .detecting: "Finding speakers…"
        case .cancelling: "Stopping transcription…"
        case .deleting: "Deleting memo…"
        case .idle, .recording: "Voice Memos"
        }
    }
}

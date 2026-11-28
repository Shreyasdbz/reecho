// MenuContent.swift
// The menu shown from the menu bar icon.

import ReechoCore
import SwiftUI

struct MenuContent: View {
    let model: AppModel
    let engineHost: EngineHost
    let microphoneCheck: MicrophoneCheck
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(statusText)
        switch model.hotkeyPermission {
        case .granted:
            EmptyView()
        case .listenOnly:
            Text("Escape also reaches the focused app until Accessibility is allowed")
            Button("Allow Accessibility…") { model.requestHotkeyPermission() }
        case .missing:
            Button("Allow Input Monitoring and Accessibility…") { model.requestHotkeyPermission() }
        }
        if engineHost.status != .ready {
            Text(engineHost.status.description)
        }
        if case .failed = engineHost.status {
            Button("Retry Speech Model Download") { engineHost.load() }
        }
        Divider()
        Button(microphoneCheck.isRecording ? "Stop Microphone Test" : "Test Microphone") {
            microphoneCheck.toggle()
        }
        if microphoneCheck.isRecording {
            Text("Input level \(Int((microphoneCheck.level * 100).rounded()))%")
        }
        if let message = microphoneCheck.message {
            Text(message)
        }
        if let transcript = microphoneCheck.transcript {
            Text(transcript)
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
        if let error = model.history.openError ?? model.history.history.lastError {
            Text("History is not being saved: \(error)")
        }
        Picker("Dictation Language", selection: Bindable(model.history).languageOverride) {
            Text("System Language").tag(String?.none)
            ForEach(DictationLanguage.choices, id: \.code) { Text($0.title).tag(String?.some($0.code)) }
        }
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

    private var statusText: String {
        if model.hotkeyPermission == .missing {
            return "Hotkey unavailable: permission needed"
        }
        return switch model.controller.state {
        case .idle: "Ready: hold fn or Control+Option to dictate"
        case .recording: "Listening… (Esc to cancel)"
        case .processing: "Transcribing…"
        case .inserting: "Inserting…"
        case .failed(let reason): "Failed: \(reason)"
        }
    }
}

// MenuContent.swift
// The menu shown from the menu bar icon.

import ReechoCore
import SwiftUI

struct MenuContent: View {
    let state: DictationState
    let microphoneCheck: MicrophoneCheck

    var body: some View {
        Text(statusText)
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
        Divider()
        Button("Quit Reecho") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    private var statusText: String {
        switch state {
        case .idle: "Ready"
        case .recording: "Listening…"
        case .processing: "Transcribing…"
        case .inserting: "Inserting…"
        case .failed(let reason): "Failed: \(reason)"
        }
    }
}

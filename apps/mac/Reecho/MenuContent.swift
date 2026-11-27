// MenuContent.swift
// The menu shown from the menu bar icon.

import ReechoCore
import SwiftUI

struct MenuContent: View {
    let state: DictationState
    let engineHost: EngineHost
    let microphoneCheck: MicrophoneCheck

    var body: some View {
        Text(statusText)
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

// MenuContent.swift
// The menu shown from the menu bar icon.

import ReechoCore
import SwiftUI

struct MenuContent: View {
    let state: DictationState

    var body: some View {
        Text(statusText)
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

// ReechoApp.swift
// App entry point. Reecho lives in the menu bar and has no Dock icon
// (LSUIElement in Info.plist). Views and wiring only; logic belongs in ReechoCore.

import ReechoCore
import SwiftUI

@main
struct ReechoApp: App {
    @State private var session = DictationSession()
    @State private var engineHost: EngineHost
    @State private var microphoneCheck: MicrophoneCheck

    init() {
        // Load the speech model at launch so the first dictation does not wait for it.
        let host = EngineHost()
        host.load()
        _engineHost = State(initialValue: host)
        _microphoneCheck = State(initialValue: MicrophoneCheck(engine: host.engine))
    }

    var body: some Scene {
        MenuBarExtra("Reecho", systemImage: MenuBarIcon.symbolName(for: session.state)) {
            MenuContent(state: session.state, engineHost: engineHost, microphoneCheck: microphoneCheck)
        }
    }
}

/// Maps the dictation state to the menu bar symbol.
enum MenuBarIcon {
    static func symbolName(for state: DictationState) -> String {
        switch state {
        case .idle: "waveform"
        case .recording: "waveform.circle.fill"
        case .processing, .inserting: "ellipsis.circle"
        case .failed: "exclamationmark.triangle"
        }
    }
}

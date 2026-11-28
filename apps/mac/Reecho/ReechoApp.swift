// ReechoApp.swift
// App entry point. Reecho lives in the menu bar and has no Dock icon
// (LSUIElement in Info.plist). Views and wiring only; logic belongs in ReechoCore.

import ReechoCore
import SwiftUI

@main
struct ReechoApp: App {
    @State private var model: AppModel
    @State private var engineHost: EngineHost
    @State private var microphoneCheck: MicrophoneCheck

    init() {
        // Load the speech model at launch so the first dictation does not wait for it.
        let host = EngineHost()
        host.load()
        _engineHost = State(initialValue: host)
        _model = State(initialValue: AppModel(engine: host.engine))
        _microphoneCheck = State(initialValue: MicrophoneCheck(engine: host.engine))
    }

    var body: some Scene {
        MenuBarExtra("Reecho", systemImage: symbolName) {
            MenuContent(model: model, engineHost: engineHost, microphoneCheck: microphoneCheck)
        }
        Window("Reecho History", id: HistoryWindow.windowID) {
            HistoryWindow(wiring: model.history)
        }
    }

    private var symbolName: String {
        model.hotkeyPermission == .missing
            ? "exclamationmark.triangle" : MenuBarIcon.symbolName(for: model.controller.state)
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

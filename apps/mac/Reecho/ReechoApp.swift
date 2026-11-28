// ReechoApp.swift
// App entry point. Reecho lives in the menu bar and has no Dock icon
// (LSUIElement in Info.plist). Views and wiring only; logic belongs in ReechoCore.

import ReechoCore
import SwiftUI

@main
struct ReechoApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra("Reecho", systemImage: symbolName) {
            MenuContent(model: delegate.model)
        }
        Window("Reecho History", id: HistoryWindow.windowID) {
            HistoryWindow(wiring: delegate.model.history)
        }
    }

    private var symbolName: String {
        MenuStatus.symbolName(
            state: delegate.model.controller.state, health: delegate.model.healthIssues,
            handsFree: delegate.model.isDictationHandsFree)
    }
}

/// Owns the app model and shows the pill and first-run setup once the app has launched; the menu
/// bar scene alone creates no window to do that from.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel(engineHost: EngineHost())

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
    }
}

// ReechoApp.swift
// App entry point. Reecho is a menu bar app: its scene is the menu bar item
// and its panel. The main window and setup are opened by WindowPresenter,
// which also shows the Dock icon while one of them is open.

import AppKit
import ReechoCore
import SwiftUI

@main
struct ReechoApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuPanel(model: delegate.model)
        } label: {
            let glyph = MenuStatus.glyph(
                state: delegate.model.controller.state, health: delegate.model.healthIssues,
                handsFree: delegate.model.isDictationHandsFree)
            Image(glyph.assetName).accessibilityLabel(glyph.accessibilityLabel)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel(engineHost: EngineHost())

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
    }

    /// A click on the Dock icon, or opening the app again from Finder or Spotlight, opens the main window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if model.isOnboardingOpen { model.windows.focus(.onboarding) } else { model.openMain() }
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

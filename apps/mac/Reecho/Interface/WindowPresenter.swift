// WindowPresenter.swift
// Opens the app's ordinary windows (setup, settings, dictionary, acknowledgements). The
// app has no Dock icon and its only scene is the menu bar item, so these are
// created here and brought to the front by hand.

import AppKit
import SwiftUI

@MainActor
final class WindowPresenter: NSObject, NSWindowDelegate {
    enum Kind: String {
        case onboarding
        case settings
        case dictionary
        case acknowledgements

        var title: String {
            switch self {
            case .onboarding: "Set Up Reecho"
            case .settings: "Reecho Settings"
            case .dictionary: "Dictionary"
            case .acknowledgements: "Acknowledgements"
            }
        }
    }

    private var windows: [Kind: NSWindow] = [:]
    private var closeHandlers: [Kind: () -> Void] = [:]

    /// Shows the window, creating it the first time.
    /// - Parameter onClose: Called when the window closes, by the user or by `close`.
    func show(_ kind: Kind, model: AppModel, onClose: (() -> Void)? = nil) {
        closeHandlers[kind] = onClose
        let window = windows[kind] ?? makeWindow(kind, model: model)
        windows[kind] = window
        // Without this the window opens behind the frontmost app.
        NSApplication.shared.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func close(_ kind: Kind) {
        windows[kind]?.close()
    }

    private func makeWindow(_ kind: Kind, model: AppModel) -> NSWindow {
        let content: AnyView =
            switch kind {
            case .onboarding: AnyView(OnboardingView(model: model))
            case .settings: AnyView(SettingsView(model: model))
            case .dictionary: AnyView(DictionaryView(dictionary: model.dictionary))
            case .acknowledgements: AnyView(AcknowledgementsView())
            }
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.title = kind.title
        window.identifier = NSUserInterfaceItemIdentifier(kind.rawValue)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        if kind == .dictionary { window.styleMask = [.titled, .closable, .resizable, .miniaturizable] }
        if kind == .onboarding {
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
        }
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
            let kind = window.identifier.flatMap({ Kind(rawValue: $0.rawValue) })
        else { return }
        closeHandlers[kind]?()
        closeHandlers[kind] = nil
    }
}

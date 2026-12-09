// WindowPresenter.swift
// Opens the app's ordinary windows (the main window and setup) and decides
// whether Reecho shows in the Dock. The app's only scene is the menu bar
// item, so these windows are created here and brought to the front by hand.
// While one is open the app is a regular app with a Dock icon, so the window
// can be found with Command-Tab; when the last closes it is a menu bar app
// again (the rule is `DockPresence` in ReechoCore).

import AppKit
import ReechoCore
import SwiftUI

@MainActor
final class WindowPresenter: NSObject, NSWindowDelegate {
    enum Kind: String {
        case onboarding
        case main

    }

    private var windows: [Kind: NSWindow] = [:]
    private var closeHandlers: [Kind: () -> Void] = [:]
    private let studioUndoManager = UndoManager()

    /// Shows the window, creating it the first time.
    /// - Parameter onClose: Called when the window closes, by the user or by `close`.
    func show(_ kind: Kind, model: AppModel, onClose: (() -> Void)? = nil) {
        closeHandlers[kind] = onClose
        let window = windows[kind] ?? makeWindow(kind, model: model)
        windows[kind] = window
        updateDockPresence(opening: kind)
        // Without this the window opens behind the frontmost app.
        NSApplication.shared.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Brings an open window to the front; does nothing when it is closed.
    func focus(_ kind: Kind) {
        guard isOpen(kind) else { return }
        NSApplication.shared.activate(ignoringOtherApps: true)
        windows[kind]?.makeKeyAndOrderFront(nil)
    }

    func close(_ kind: Kind) {
        windows[kind]?.close()
    }

    func isOpen(_ kind: Kind) -> Bool {
        windows[kind]?.isVisible ?? false
    }

    private func makeWindow(_ kind: Kind, model: AppModel) -> NSWindow {
        let content: AnyView =
            switch kind {
            case .onboarding: AnyView(OnboardingView(model: model))
            case .main: AnyView(MainWindowView(model: model))
            }
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.identifier = NSUserInterfaceItemIdentifier(kind.rawValue)
        switch kind {
        case .onboarding:
            window.title = "Set Up Reecho"
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
        case .main:
            window.title = model.mainPage.title
            // The split view supplies the sidebar, the title and the toolbar.
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.toolbarStyle = .unified
            window.contentMinSize = Layout.mainWindowMinimum
            window.setContentSize(Layout.mainWindowSize)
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
        updateDockPresence(closing: kind)
    }

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? {
        window.identifier?.rawValue == Kind.main.rawValue ? studioUndoManager : nil
    }

    private func updateDockPresence(opening: Kind? = nil, closing: Kind? = nil) {
        func open(_ kind: Kind) -> Bool { kind != closing && (kind == opening || isOpen(kind)) }
        let shows = DockPresence.showsInDock(mainWindowOpen: open(.main), onboardingOpen: open(.onboarding))
        let policy: NSApplication.ActivationPolicy = shows ? .regular : .accessory
        if NSApplication.shared.activationPolicy() != policy { NSApplication.shared.setActivationPolicy(policy) }
    }
}

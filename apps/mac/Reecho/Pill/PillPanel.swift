// PillPanel.swift
// The window that carries the pill: a borderless, non-activating panel that
// cannot become key or main, so showing it or clicking it never takes focus
// from the app being dictated into. It is on every Space, over full-screen
// apps, and sits at the bottom centre of the screen the pointer is on, above
// the Dock.

import AppKit
import ReechoCore
import SwiftUI

private final class NonKeyPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class PillPanel {
    private let panel: NSPanel
    private var observers: [any NSObjectProtocol] = []

    /// Room around the largest pill for its shadow and the error shake.
    static var margin: Double {
        let shadow = Elevation.floating.shadow(isDark: true)
        return shadow.radius + shadow.y
    }
    /// Distance from the bottom of the usable screen area to the pill.
    private static let bottomInset = 6.0

    init(model: AppModel) {
        let size = NSSize(
            width: PillSize.maximum.width + 2 * Self.margin, height: PillSize.maximum.height + 2 * Self.margin)
        panel = NonKeyPanel(
            contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        panel.animationBehavior = .none
        panel.acceptsMouseMovedEvents = true
        let host = NSHostingView(rootView: PillView(model: model))
        host.frame = NSRect(origin: .zero, size: size)
        panel.contentView = host
        observers.append(
            NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.reposition() }
            })
        reposition()
        panel.orderFrontRegardless()
    }

    /// Puts the pill on the screen the pointer is on. Called when a dictation starts and periodically.
    func reposition() {
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        let origin = NSPoint(
            x: (area.midX - panel.frame.width / 2).rounded(),
            y: area.minY + Self.bottomInset - Self.margin)
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }
}

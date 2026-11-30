// LiveIndicatorPanel.swift
// A minimal, borderless, non-activating vertical capsule docked to the right
// screen edge while Studio is recording or paused. Joins all Spaces, floats
// over full-screen apps, hides itself from screen capture (sharingType = .none),
// accepts first-click without focus, and remembers its vertical edge position
// per display.

import AppKit
import ReechoCore
import SwiftUI

private final class NonKeyIndicatorPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// NSHostingView subclass that delivers the very first click even when the
/// owning non-activating panel is not key or focused.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class LiveIndicatorPanel {
    private let panel: NSPanel
    private let model: AppModel
    private var observers: [any NSObjectProtocol] = []

    private var isDragging = false
    private var dragStartMouseY = 0.0
    private var dragStartOriginY = 0.0

    /// Shadow margin around the indicator capsule.
    static var margin: Double {
        let shadow = Elevation.floating.shadow(isDark: true)
        return shadow.radius + shadow.y
    }

    init(model: AppModel) {
        self.model = model
        let size = NSSize(
            width: EdgeIndicatorPlacement.expandedWidth + 2 * Self.margin,
            height: EdgeIndicatorPlacement.capsuleSize.height + 2 * Self.margin)
        panel = NonKeyIndicatorPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)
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
        // Privacy: exclude the live recording indicator from screenshots and screen sharing.
        panel.sharingType = .none

        let host = FirstMouseHostingView(rootView: LiveIndicatorView(model: model))
        host.frame = NSRect(origin: .zero, size: size)
        panel.contentView = host

        observers.append(
            NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.syncVisibilityAndPosition() }
            })
        observers.append(
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.syncVisibilityAndPosition() }
            })

        syncVisibilityAndPosition()
    }

    #if DEBUG
        /// Debug-only helper so automated UI capture scripts can screenshot the indicator.
        func setDebugCapturable(_ capturable: Bool) {
            panel.sharingType = capturable ? .readOnly : .none
        }
    #endif

    /// Shows or hides the panel immediately and keeps it docked to the right screen edge.
    func syncVisibilityAndPosition() {
        let visible = model.liveIndicatorState != .hidden
        guard visible else {
            isDragging = false
            panel.ignoresMouseEvents = true
            if panel.isVisible { panel.orderOut(nil) }
            return
        }
        panel.ignoresMouseEvents = false
        reposition()
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    /// Places the indicator on the current screen's right edge using its remembered vertical fraction.
    func reposition() {
        guard !isDragging else { return }
        let pointer = NSEvent.mouseLocation
        guard let screen = screenContaining(pointer) ?? panel.screen ?? NSScreen.main else { return }
        let savedY = model.settings.values.liveIndicatorPositions.normalizedY(for: screen.reechoDisplayID)
        let target = EdgeIndicatorPlacement.panelOrigin(
            for: savedY, in: screen.visibleFrame.overlayRect, panelSize: panelSize, margin: Self.margin)
        let origin = NSPoint(x: target.x, y: target.y)
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
    }

    /// Slides the indicator vertically along the right edge during a drag.
    func dragChanged() {
        let mouse = NSEvent.mouseLocation
        if !isDragging {
            isDragging = true
            dragStartMouseY = mouse.y
            dragStartOriginY = panel.frame.origin.y
        }
        guard let screen = screenContaining(mouse) ?? panel.screen ?? NSScreen.main else { return }
        let raw = OverlayPoint(x: panel.frame.origin.x, y: dragStartOriginY + (mouse.y - dragStartMouseY))
        let clamped = EdgeIndicatorPlacement.clampedOrigin(
            raw, in: screen.visibleFrame.overlayRect, panelSize: panelSize, margin: Self.margin)
        panel.setFrameOrigin(NSPoint(x: clamped.x, y: clamped.y))
    }

    /// Persists the vertical edge position for the current display.
    func dragEnded() {
        defer { isDragging = false }
        guard isDragging, let screen = panel.screen ?? screenContaining(NSEvent.mouseLocation) ?? NSScreen.main else {
            return
        }
        let origin = OverlayPoint(x: panel.frame.origin.x, y: panel.frame.origin.y)
        let clamped = EdgeIndicatorPlacement.clampedOrigin(
            origin, in: screen.visibleFrame.overlayRect, panelSize: panelSize, margin: Self.margin)
        panel.setFrameOrigin(NSPoint(x: clamped.x, y: clamped.y))
        let fraction = EdgeIndicatorPlacement.normalizedY(
            from: clamped, in: screen.visibleFrame.overlayRect, panelSize: panelSize, margin: Self.margin)
        model.settings.values.liveIndicatorPositions.setNormalizedY(fraction, for: screen.reechoDisplayID)
    }

    /// Resets saved vertical positions and re-centres the indicator on the right edge.
    func resetPosition() {
        isDragging = false
        model.settings.values.liveIndicatorPositions.resetAll()
        reposition()
    }

    private var panelSize: PillSize {
        PillSize(width: panel.frame.width, height: panel.frame.height)
    }

    private func screenContaining(_ point: NSPoint) -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(point) }
    }
}

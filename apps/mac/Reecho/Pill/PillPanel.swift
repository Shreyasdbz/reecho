// PillPanel.swift
// The window that carries the unified floating overlay: a borderless,
// non-activating panel that cannot become key or main, so showing, dragging or
// clicking it never takes focus from the frontmost app. It joins all Spaces,
// floats over full-screen apps, remembers its position per display, and resets
// to bottom centre with a spring when shaken during a drag.

import AppKit
import CoreGraphics
import QuartzCore
import ReechoCore
import SwiftUI

private final class NonKeyPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class PillPanel {
    private let panel: NSPanel
    private let model: AppModel
    private var observers: [any NSObjectProtocol] = []

    private var isDragging = false
    private var dragResetTriggered = false
    private var lastEscapeCancelUptime = -Double.infinity
    private var dragStartMouse = NSPoint.zero
    private var dragStartOrigin = NSPoint.zero
    private var shakeDetector = DragShakeDetector()
    private var escapeMonitor: Any?

    /// Room around the largest overlay for its shadow and the error shake.
    static var margin: Double {
        let shadow = Elevation.floating.shadow(isDark: true)
        return shadow.radius + shadow.y
    }

    init(model: AppModel) {
        self.model = model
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
        observers.append(
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.reposition() }
            })
        reposition()
        panel.orderFrontRegardless()
    }

    /// Places the overlay on the screen the pointer is on using its remembered per-display
    /// position, or default bottom centre if none is stored. Skipped during an active drag.
    func reposition() {
        guard !isDragging else { return }
        let pointer = NSEvent.mouseLocation
        guard let screen = screenContaining(pointer) ?? NSScreen.main else { return }
        let saved = model.settings.values.overlayPositions.position(for: screen.reechoDisplayID)
        let target = OverlayPlacement.panelOrigin(
            for: saved, in: screen.visibleFrame.overlayRect, panelSize: panelSize, margin: Self.margin)
        let origin = NSPoint(x: target.x, y: target.y)
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    /// Handles pointer movement while dragging the overlay.
    func dragChanged(reduceMotion: Bool) {
        if dragResetTriggered { return }
        let currentMouse = NSEvent.mouseLocation
        if !isDragging {
            isDragging = true
            dragStartMouse = currentMouse
            dragStartOrigin = panel.frame.origin
            shakeDetector.reset()
            installEscapeMonitor()
        }

        let now = ProcessInfo.processInfo.systemUptime
        if shakeDetector.record(point: OverlayPoint(x: currentMouse.x, y: currentMouse.y), at: now) {
            dragResetTriggered = true
            isDragging = false
            removeEscapeMonitor()
            resetPositionForCurrentScreen(animated: !reduceMotion)
            model.playOverlayResetHaptic()
            NSAccessibility.post(
                element: panel, notification: .announcementRequested,
                userInfo: [
                    .announcement: "Overlay position reset",
                    .priority: NSAccessibilityPriorityLevel.medium.rawValue,
                ])
            return
        }

        let raw = OverlayPoint(
            x: dragStartOrigin.x + (currentMouse.x - dragStartMouse.x),
            y: dragStartOrigin.y + (currentMouse.y - dragStartMouse.y))
        guard let screen = screenContaining(currentMouse) ?? panel.screen ?? NSScreen.main else { return }
        let clamped = OverlayPlacement.clampedOrigin(
            raw, in: screen.visibleFrame.overlayRect, panelSize: panelSize, margin: Self.margin)
        panel.setFrameOrigin(NSPoint(x: clamped.x, y: clamped.y))
    }

    /// Commits the dragged position for the destination display.
    func dragEnded() {
        removeEscapeMonitor()
        defer {
            isDragging = false
            dragResetTriggered = false
            shakeDetector.reset()
        }
        guard isDragging, !dragResetTriggered else { return }
        let center = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        guard let screen = screenContaining(center) ?? panel.screen ?? NSScreen.main else { return }
        let normalized = OverlayPlacement.normalized(
            from: OverlayPoint(x: panel.frame.origin.x, y: panel.frame.origin.y),
            in: screen.visibleFrame.overlayRect, panelSize: panelSize, margin: Self.margin)
        model.settings.values.overlayPositions.setPosition(normalized, for: screen.reechoDisplayID)
    }

    /// Clears the saved position for the overlay's current display and snaps to default bottom centre.
    func resetPositionForCurrentScreen(animated: Bool) {
        let center = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        guard let screen = screenContaining(center) ?? panel.screen ?? NSScreen.main else { return }
        model.settings.values.overlayPositions.reset(displayID: screen.reechoDisplayID)
        moveToDefault(on: screen, animated: animated)
    }

    /// Clears all per-display custom positions and returns the overlay to default bottom centre.
    func resetAllPositions(animated: Bool) {
        model.settings.values.overlayPositions.resetAll()
        let center = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        guard let screen = screenContaining(center) ?? panel.screen ?? NSScreen.main else { return }
        moveToDefault(on: screen, animated: animated)
    }

    /// Consumes an Escape-key cancel when an overlay drag is active (or was just cancelled by
    /// Escape via the global key monitor), so dragging during dictation never discards the session.
    func consumeEscapeCancelIfActive() -> Bool {
        if isDragging {
            cancelDrag()
            return true
        }
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastEscapeCancelUptime < 0.15 {
            lastEscapeCancelUptime = -.infinity
            return true
        }
        return false
    }

    private func cancelDrag() {
        guard isDragging else { return }
        isDragging = false
        dragResetTriggered = true
        lastEscapeCancelUptime = ProcessInfo.processInfo.systemUptime
        removeEscapeMonitor()
        shakeDetector.reset()
        panel.setFrameOrigin(dragStartOrigin)
    }

    private func moveToDefault(on screen: NSScreen, animated: Bool) {
        let target = OverlayPlacement.panelOrigin(
            for: nil, in: screen.visibleFrame.overlayRect, panelSize: panelSize, margin: Self.margin)
        let origin = NSPoint(x: target.x, y: target.y)
        guard animated else {
            panel.setFrameOrigin(origin)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.34
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.28, 0.36, 1.0)
            panel.animator().setFrameOrigin(origin)
        }
    }

    private func installEscapeMonitor() {
        removeEscapeMonitor()
        escapeMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return }
            Task { @MainActor in self?.cancelDrag() }
        }
    }

    private func removeEscapeMonitor() {
        if let escapeMonitor {
            NSEvent.removeMonitor(escapeMonitor)
            self.escapeMonitor = nil
        }
    }

    private var panelSize: PillSize {
        PillSize(width: panel.frame.width, height: panel.frame.height)
    }

    private func screenContaining(_ point: NSPoint) -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(point) }
    }
}

extension NSRect {
    fileprivate var overlayRect: OverlayRect {
        OverlayRect(minX: minX, minY: minY, width: width, height: height)
    }
}

extension NSScreen {
    /// Stable per-display identifier backed by CoreGraphics display UUID.
    fileprivate var reechoDisplayID: String {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return "default"
        }
        let displayID = CGDirectDisplayID(number.uint32Value)
        if let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
            let text = CFUUIDCreateString(nil, uuid) as String?
        {
            return text
        }
        return String(displayID)
    }
}

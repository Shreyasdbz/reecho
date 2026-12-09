// Presents dictation progress next to the focused target without accepting input.

import AppKit
import ReechoCore
import SwiftUI

@MainActor
final class TargetProcessingPanel {
    private let panel: NSPanel
    private weak var model: AppModel?
    private var announced = false
    private var activationObserver: (any NSObjectProtocol)?
    private var mouseMonitor: Any?
    private var keyMonitor: Any?

    init(model: AppModel) {
        self.model = model
        panel = NonKeyPanel(
            contentRect: CGRect(origin: .zero, size: TargetProcessingFeedback.size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.animationBehavior = .none
        panel.contentView = NSHostingView(rootView: TargetProcessingView(model: model))
    }

    func beginSession() {
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak model] _ in
            Task { @MainActor in model?.processingTargetMayHaveChanged() }
        }
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
            [weak model] _ in
            Task { @MainActor in model?.processingTargetMayHaveChanged() }
        }
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak model] event in
            guard event.keyCode == 48 else { return }
            Task { @MainActor in model?.processingTargetMayHaveChanged() }
        }
    }

    func show(at origin: CGPoint) {
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
        guard !panel.isVisible else { return }
        panel.orderFrontRegardless()
        if !announced {
            announced = true
            NSAccessibility.post(
                element: panel, notification: .announcementRequested,
                userInfo: [
                    .announcement: TargetProcessingFeedback.accessibilityLabel,
                    .priority: NSAccessibilityPriorityLevel.medium.rawValue,
                ])
        }
    }

    func hide() {
        if panel.isVisible { panel.orderOut(nil) }
    }

    func endSession() {
        hide()
        announced = false
        if let activationObserver { NSWorkspace.shared.notificationCenter.removeObserver(activationObserver) }
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        activationObserver = nil
        mouseMonitor = nil
        keyMonitor = nil
    }
}

private struct TargetProcessingView: View {
    let model: AppModel
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    var body: some View {
        ProcessingPulse(travels: !reduceMotion)
            .frame(width: TargetProcessingFeedback.size.width, height: TargetProcessingFeedback.size.height)
            .background(Color(Palette.pillControl), in: Capsule())
            .overlay(Capsule().strokeBorder(Color(Palette.pillContentMuted).opacity(0.4)))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(TargetProcessingFeedback.accessibilityLabel)
    }

    private var reduceMotion: Bool {
        #if DEBUG
            if let forced = model.pill.forcedReduceMotion { return forced }
        #endif
        return systemReduceMotion
    }
}

// ShortcutRecordingSheet.swift
// Captures native keyboard events while the Keys sheet has focus.

import AppKit
import ReechoCore
import SwiftUI

struct ShortcutRecordingSheet: View {
    let model: AppModel
    let action: ShortcutAction

    @Environment(\.dismiss) private var dismiss
    @State private var recorder = ShortcutRecorder()
    @State private var candidate: HotkeyTrigger?
    @State private var message: String?
    @State private var monitor: Any?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(action.title).font(.headline)
            Text(candidate?.displayName(keyLabels: model.settings.keyLabels) ?? "Press a shortcut").font(.title2)
            if let message {
                Text(message).foregroundStyle(.secondary)
            }
            HStack {
                if action == .pasteLast, model.settings.values.pasteLastKey != nil {
                    Button("Turn Off") {
                        model.settings.values.disablePasteLastShortcut()
                        dismiss()
                    }
                }
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(candidate == nil || message != nil)
            }
        }
        .padding(20)
        .frame(width: 360)
        .onAppear {
            model.setRecordingShortcut(true)
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
                guard let native = event.cgEvent else { return event }
                let input = HotkeyListener.input(type: native.type, event: native)
                let consume = MainActor.assumeIsolated { handle(input) }
                return consume ? nil : event
            }
        }
        .onDisappear {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            model.setRecordingShortcut(false)
        }
        .onChange(of: message) { _, message in
            guard let message, let window = NSApp.keyWindow else { return }
            NSAccessibility.post(
                element: window, notification: .announcementRequested,
                userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            dismiss()
        }
    }

    private func handle(_ input: HotkeyInput) -> Bool {
        // Leave unmodified Tab, Return, and Space available for standard button navigation.
        if case .keyDown(let code, let modifiers, _) = input,
            code == 48 && modifiers.standardModifiers.subtracting(.shift).isEmpty
                || (code == 36 || code == 49) && modifiers.standardModifiers.isEmpty
        {
            _ = recorder.handle(input)
            return false
        }
        switch recorder.handle(input) {
        case .captured(let shortcut):
            candidate = shortcut
            var settings = model.settings.values
            message = settings.setShortcut(shortcut, for: action)
        case .cancelled:
            dismiss()
        case nil:
            break
        }
        return true
    }

    private func save() {
        guard let candidate else { return }
        message = model.settings.values.setShortcut(candidate, for: action)
        if message == nil { dismiss() }
    }
}

// Reveals a row's copy button on hover or keyboard focus and confirms a successful copy.

import AppKit
import ReechoCore
import SwiftUI

enum Clipboard {
    @discardableResult
    static func copy(_ text: String) -> Bool {
        NSPasteboard.general.clearContents()
        return NSPasteboard.general.setString(text, forType: .string)
    }
}

struct RowCopyAction: ViewModifier {
    let title: String
    let target: String
    let isSelected: Bool
    let copy: () async -> Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @FocusState private var focused: Bool
    @State private var hovering = false
    @State private var copied: UUID?

    func body(content: Content) -> some View {
        let visible = hovering || focused || isSelected || voiceOverEnabled || copied != nil
        HStack(spacing: Spacing.xs) {
            content.frame(maxWidth: .infinity, alignment: .leading)
            Button {
                Task {
                    if await copy() {
                        copied = UUID()
                        if voiceOverEnabled, let window = NSApp.keyWindow {
                            NSAccessibility.post(
                                element: window, notification: .announcementRequested,
                                userInfo: [
                                    .announcement: "Copied to the clipboard",
                                    .priority: NSAccessibilityPriorityLevel.medium.rawValue,
                                ])
                        }
                    }
                }
            } label: {
                Image(systemName: copied == nil ? "doc.on.doc" : "checkmark")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focused($focused)
            .accessibilityLabel("\(title): \(target)")
            .accessibilityValue(copied == nil ? "" : "Copied")
            .help(copied == nil ? title : "Copied")
            .opacity(visible ? 1 : 0)
            .allowsHitTesting(visible)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: visible)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .task(id: copied) {
            guard copied != nil else { return }
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { copied = nil }
        }
    }
}

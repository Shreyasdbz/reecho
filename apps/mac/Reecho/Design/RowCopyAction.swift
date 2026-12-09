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
    let copy: () async -> Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool
    @State private var hovering = false
    @State private var copied: UUID?

    func body(content: Content) -> some View {
        let visible = hovering || focused || copied != nil
        HStack(spacing: Spacing.xs) {
            content.frame(maxWidth: .infinity, alignment: .leading)
            Button {
                Task {
                    if await copy() { copied = UUID() }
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
            .accessibilityLabel("Copy")
            .accessibilityValue(copied == nil ? "" : "Copied")
            .help(copied == nil ? "Copy" : "Copied")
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

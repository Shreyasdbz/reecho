// MenuPanel.swift
// The panel shown from the menu bar icon: what Reecho is doing, anything that
// is wrong with its fix, the last transcript, and the ways into the main
// window, setup and quit. The words come from ReechoCore (MenuStatus,
// HealthIssue); the look from the design tokens.

import ReechoCore
import SwiftUI

struct MenuPanel: View {
    let model: AppModel

    var body: some View {
        let issues = model.healthIssues
        let state = model.controller.state
        VStack(alignment: .leading, spacing: 0) {
            header(state: state, issues: issues)
            ForEach(issues.indices, id: \.self) { index in
                if case .modelPreparing = issues[index] {
                    EmptyView()
                } else {
                    MenuDivider()
                    issueBlock(issues[index])
                }
            }
            if let transcript = model.history.history.lastTranscript {
                MenuDivider()
                lastTranscript(transcript)
            }
            MenuDivider()
            VStack(spacing: 0) {
                MenuRow(title: "Open Reecho", symbol: "macwindow", shortcut: "⌘O") { open(.general) }
                    .keyboardShortcut("o")
                MenuRow(title: "History", symbol: MainPage.history.symbolName) { open(.history) }
                MenuRow(title: "Settings…", symbol: MainPage.general.symbolName, shortcut: "⌘,") { open(.general) }
                    .keyboardShortcut(",")
                MenuRow(title: "Setup Guide…", symbol: "checklist") {
                    dismissPanel()
                    model.openOnboarding()
                }
                #if DEBUG
                    Menu {
                        ForEach(InsertionSample.allCases, id: \.self) { sample in
                            Button(sample.title) {
                                dismissPanel()
                                model.insertion.debug?.insert(sample, after: .seconds(3))
                            }
                        }
                    } label: {
                        Text("Debug: Insert Sample Text in 3 s").textStyle(TypeScale.body, Palette.textSecondary)
                    }
                    .menuStyle(.borderlessButton)
                    .padding(.horizontal, Spacing.md)
                    .padding(.vertical, Spacing.xs)
                #endif
            }
            .padding(.vertical, Spacing.xs)
            MenuDivider()
            MenuRow(title: "Quit Reecho", symbol: "power", shortcut: "⌘Q") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
                .padding(.vertical, Spacing.xs)
        }
        .frame(width: Layout.menuWidth)
        .background(Color(Palette.window))
    }

    private func header(state: DictationState, issues: [HealthIssue]) -> some View {
        HStack(alignment: .top, spacing: Spacing.md) {
            Image(MenuStatus.glyph(state: state, health: issues).assetName)
                .foregroundStyle(Color(state == .recording ? Palette.accent : Palette.textPrimary))
                .frame(width: Layout.symbolWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(MenuStatus.line(state: state, health: issues, hotkey: model.settings.hotkeyConfiguration))
                    .textStyle(TypeScale.bodyEmphasis)
                    .fixedSize(horizontal: false, vertical: true)
                Text(model.healthFacts.engine.description)
                    .textStyle(TypeScale.caption, Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.md)
        .accessibilityElement(children: .combine)
    }

    private func issueBlock(_ issue: HealthIssue) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.sm) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color(issue.isBlocking ? Palette.danger : Palette.warning))
                    .font(.token(TypeScale.callout))
                    .accessibilityHidden(true)
                Text(issue.title).textStyle(TypeScale.bodyEmphasis)
            }
            Text(issue.detail).textStyle(TypeScale.callout, Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let fix = issue.fix {
                Button(fix.title) {
                    dismissPanel()
                    model.perform(fix)
                }
                .buttonStyle(.reechoSecondary)
                .padding(.top, Spacing.xs)
            }
        }
        .padding(Spacing.md)
    }

    private func lastTranscript(_ transcript: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("LAST TRANSCRIPT").textStyle(TypeScale.caption, Palette.textTertiary).tracking(0.6)
            Text(transcript).textStyle(TypeScale.callout).lineLimit(3)
            HStack(spacing: Spacing.sm) {
                Button("Paste") {
                    dismissPanel()
                    model.pasteLast()
                }
                .buttonStyle(.reechoSecondary)
                .accessibilityLabel("Paste Last Transcript")
                Button("Copy") {
                    model.history.copy(transcript)
                    dismissPanel()
                }
                .buttonStyle(.reechoSecondary)
                .accessibilityLabel("Copy Last Transcript")
                Spacer()
                if let keys = model.settings.hotkeyConfiguration.pasteLast?.displayName {
                    Text(keys).textStyle(TypeScale.caption, Palette.textTertiary)
                }
            }
        }
        .padding(Spacing.md)
    }

    private func open(_ page: MainPage) {
        dismissPanel()
        model.openMain(page)
    }

    /// Closes the panel, as choosing an item closes a menu.
    private func dismissPanel() {
        NSApplication.shared.keyWindow?.close()
    }
}

private struct MenuDivider: View {
    var body: some View {
        Rectangle().fill(Color(Palette.separator)).frame(height: 1)
    }
}

/// One row of the panel: a symbol, a title and its shortcut, highlighted under the pointer.
private struct MenuRow: View {
    let title: String
    let symbol: String
    var shortcut: String?
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.sm) {
                Image(systemName: symbol)
                    .foregroundStyle(Color(Palette.textSecondary))
                    .frame(width: Layout.symbolWidth)
                    .accessibilityHidden(true)
                Text(title).textStyle(TypeScale.body)
                Spacer()
                if let shortcut { Text(shortcut).textStyle(TypeScale.caption, Palette.textTertiary) }
            }
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xs + Spacing.xxs)
            .background(
                hovered ? Color(Palette.surfaceSunken) : .clear,
                in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Spacing.xs)
        .onHover { hovered = $0 }
    }
}

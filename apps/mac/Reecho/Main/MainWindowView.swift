// MainWindowView.swift
// The main window: a sidebar of pages on the left and the chosen page on the
// right. Which pages exist, their order and names are in ReechoCore
// (`MainPage`); each page's view is in this folder.

import ReechoCore
import SwiftUI

struct MainWindowView: View {
    @Bindable var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(model: model)
            Rectangle().fill(Color(Palette.separator)).frame(width: 1)
            page(model.mainPage)
                .id(model.mainPage)
                .transition(.opacity)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(Palette.window))
        }
        .animation(Animation(Motion(reduceMotion: reduceMotion).quick), value: model.mainPage)
        .tint(Color(Palette.accentFill))
        .ignoresSafeArea(.container, edges: .top)
        .frame(minWidth: Layout.mainWindowMinimum.width, minHeight: Layout.mainWindowMinimum.height)
    }

    @ViewBuilder
    private func page(_ page: MainPage) -> some View {
        switch page {
        case .general: GeneralPage(model: model)
        case .keys: KeysPage(model: model)
        case .dictionary: DictionaryPage()
        case .history: HistoryPage(wiring: model.history)
        case .sounds: SoundsPage(model: model)
        case .models: ModelsPage(model: model)
        case .privacy: PrivacyPage(model: model)
        case .about: AboutPage(model: model)
        }
    }
}

private struct Sidebar: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(MainPage.groups.indices, id: \.self) { index in
                if index > 0 {
                    Rectangle().fill(Color(Palette.separator)).frame(height: 1)
                        .padding(.horizontal, Spacing.sm)
                        .padding(.vertical, Spacing.sm)
                }
                ForEach(MainPage.groups[index]) { page in
                    SidebarRow(page: page, selected: model.mainPage == page) { model.mainPage = page }
                }
            }
            Spacer(minLength: Spacing.lg)
            status
        }
        .padding(.horizontal, Spacing.sm)
        .padding(.top, Layout.titleBarInset)
        .padding(.bottom, Spacing.md)
        .frame(width: Layout.sidebarWidth)
        .frame(maxHeight: .infinity)
        .background(Color(Palette.sidebar))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pages")
    }

    /// What Reecho is doing, at the foot of the sidebar.
    private var status: some View {
        let issues = model.healthIssues
        let blocked = issues.contains(where: \.isBlocking)
        return HStack(alignment: .top, spacing: Spacing.sm) {
            Circle()
                .fill(Color(blocked ? Palette.warning : Palette.success))
                .frame(width: Spacing.sm, height: Spacing.sm)
                .padding(.top, Spacing.xs)
                .accessibilityHidden(true)
            Text(
                MenuStatus.line(
                    state: model.controller.state, health: issues, hotkey: model.settings.hotkeyConfiguration)
            )
            .textStyle(TypeScale.caption, Palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Spacing.sm)
    }
}

private struct SidebarRow: View {
    let page: MainPage
    let selected: Bool
    let select: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: Spacing.sm) {
                Image(systemName: page.symbolName)
                    .frame(width: Layout.symbolWidth)
                    .accessibilityHidden(true)
                Text(page.title)
                Spacer(minLength: 0)
            }
            .textStyle(
                selected ? TypeScale.bodyEmphasis : TypeScale.body, selected ? Palette.accent : Palette.textPrimary
            )
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xs + Spacing.xxs)
            .background(
                selected ? Color(Palette.accentSoft) : hovered ? Color(Palette.surfaceSunken) : .clear,
                in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("page-\(page.rawValue)")
    }
}

/// The frame every page shares: its title and subtitle, then its content in a readable column.
struct PageScaffold<Content: View>: View {
    let page: MainPage
    /// `false` for a page that scrolls a list of its own.
    var scrolls = true
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(page.title).textStyle(TypeScale.title).accessibilityAddTraits(.isHeader)
                Text(page.subtitle).textStyle(TypeScale.callout, Palette.textSecondary)
            }
            .padding(.horizontal, Spacing.xxl)
            .padding(.top, Layout.titleBarInset)
            .padding(.bottom, Spacing.lg)
            if scrolls {
                ScrollView {
                    column.padding(.bottom, Spacing.xxl)
                }
            } else {
                column.padding(.bottom, Spacing.lg)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var column: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) { content }
            .frame(maxWidth: Layout.readableWidth, alignment: .leading)
            .padding(.horizontal, Spacing.xxl)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

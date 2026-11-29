// MainWindowView.swift
// The main window: the system's split view, with a source-list sidebar of
// pages and the chosen page beside it. Which pages exist, their order and
// names are in ReechoCore (`MainPage`); each page's view is in this folder.

import ReechoCore
import SwiftUI

struct MainWindowView: View {
    @Bindable var model: AppModel
    @State private var columns: NavigationSplitViewVisibility = .all

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: selection) {
                ForEach(MainPage.SidebarSection.allCases, id: \.self) { section in
                    Section(section.rawValue) {
                        ForEach(section.pages) { page in
                            Label(page.title, systemImage: page.symbolName)
                                .tag(page)
                                .accessibilityIdentifier("page-\(page.rawValue)")
                        }
                    }
                }
            }
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 260)
        } detail: {
            VStack(spacing: 0) {
                page(model.mainPage)
            }
            .navigationTitle(model.mainPage.title)
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    Button(columns == .detailOnly ? "Show Sidebar" : "Hide Sidebar", systemImage: "sidebar.left") {
                        columns = columns == .detailOnly ? .all : .detailOnly
                    }
                    .help(columns == .detailOnly ? "Show the sidebar" : "Hide the sidebar")
                    .keyboardShortcut("s", modifiers: [.control, .command])
                }
            }
        }
        .frame(minWidth: Layout.mainWindowMinimum.width, minHeight: Layout.mainWindowMinimum.height)
    }

    /// The sidebar always has a page selected.
    private var selection: Binding<MainPage?> {
        Binding(get: { model.mainPage }, set: { if let page = $0 { model.mainPage = page } })
    }

    @ViewBuilder
    private func page(_ page: MainPage) -> some View {
        switch page {
        case .guide: QuickGuidePage(model: model)
        case .studio:
            StudioPage(studio: model.studio, canRecord: model.canStartMemo, openStorage: { model.mainPage = .storage })
                .onChange(of: model.libraryLocation.root) { _, _ in model.studio.refresh() }
                .onChange(of: model.libraryLocation.revision) { _, _ in
                    if !model.studio.playing && !model.studio.isBusy { model.studio.refresh() }
                }
        case .general: GeneralPage(model: model)
        case .storage:
            SettingsForm {
                StudioLibrarySettings(location: model.libraryLocation, busy: model.isAudioBusy)
                LibraryDictionarySettings(dictionary: model.dictionary)
            }
        case .keys: KeysPage(model: model)
        case .dictionary: DictionaryPage(dictionary: model.dictionary)
        case .history: HistoryPage(wiring: model.history) { model.mainPage = .guide }
        case .sounds: SoundsPage(model: model)
        case .models: ModelsPage(model: model)
        case .privacy: PrivacyPage(model: model)
        case .about: AboutPage(model: model)
        }
    }
}

/// A page of settings: the system's grouped form.
struct SettingsForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Form { content }.formStyle(.grouped)
    }
}

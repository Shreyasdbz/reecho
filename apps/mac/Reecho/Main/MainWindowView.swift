// MainWindowView.swift
// The main window: the system's split view, with a source-list sidebar of
// pages and the chosen page beside it. Which pages exist, their order and
// names are in ReechoCore (`MainPage`); each page's view is in this folder.

import AppKit
import ReechoCore
import SwiftUI
import UniformTypeIdentifiers

struct MainWindowView: View {
    @Bindable var model: AppModel
    @State private var columns: NavigationSplitViewVisibility = .all
    @State private var showsCommandBar = false
    @State private var settingsSearch = SettingsSearchNavigation()
    @State private var showsLive = false
    @State private var pendingCapture: StudioCaptureAction?
    @State private var audioImport: AudioImport?
    @AppStorage("studio.detectSpeakersInMemos") private var detectSpeakers = false

    private struct AudioImport: Identifiable {
        let url: URL
        let folder: LibraryFolder
        var id: URL { url }
    }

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
            .listStyle(.sidebar)
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Reecho")
                        .font(.callout.weight(.medium)).foregroundStyle(Color.accentColor)
                        .accessibilityAddTraits(.isHeader)
                    Button {
                        showsCommandBar = true
                    } label: {
                        HStack {
                            Label("Jump to…", systemImage: "magnifyingglass")
                            Spacer()
                            Text("⌘K").foregroundStyle(.secondary).accessibilityHidden(true)
                        }
                        .padding(.vertical, Spacing.xxs)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.bordered)
                    .keyboardShortcut("k")
                    .help("Open the command bar (⌘K)")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.sm)
                .background(.thinMaterial)
            }
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 260)
        } detail: {
            VStack(spacing: 0) {
                page(model.mainPage)
                    .environment(settingsSearch)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                StudioSessionBar(studio: model.studio, showsLive: model.mainPage == .studio && showsLive) {
                    if model.mainPage == .studio {
                        showsLive.toggle()
                    } else {
                        model.mainPage = .studio
                        showsLive = true
                    }
                }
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
                ToolbarItem(placement: .navigation) {
                    if columns == .detailOnly {
                        Button("Jump to…", systemImage: "magnifyingglass") { showsCommandBar = true }
                            .keyboardShortcut("k")
                            .help("Open the command bar (⌘K)")
                    }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if model.mainPage == .studio, !model.studio.entries.isEmpty, !model.studio.isBusy {
                        ForEach(StudioCaptureAction.allCases) { action in
                            Button(action.title, systemImage: action.symbol) { start(action) }
                                .labelStyle(.titleAndIcon)
                                .accessibilityLabel(action.commandTitle)
                                .help(
                                    action.shortcutAvailable(
                                        with: model.settings.hotkeyConfiguration,
                                        commandKeyLabels: model.settings.commandKeyLabels)
                                        ? "\(action.startTitle) (\(action.shortcutLabel))" : action.startTitle
                                )
                                .disabled(!canCapture)
                        }
                        Button("Import Audio…", systemImage: "square.and.arrow.down", action: importAudio)
                            .disabled(!canCapture)
                    }
                }
            }
        }
        .frame(minWidth: Layout.mainWindowMinimum.width, minHeight: Layout.mainWindowMinimum.height)
        .background(alignment: .topLeading) {
            HStack {
                ForEach(Array(MainPage.SidebarSection.library.pages.enumerated()), id: \.element) { index, page in
                    Button(page.title) { model.mainPage = page }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
                }
            }
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
        }
        .sheet(isPresented: $showsCommandBar, onDismiss: startPendingCapture) {
            MainCommandBar(
                current: model.mainPage, canCapture: canCapture, pinTarget: pinTarget,
                hotkeys: model.settings.hotkeyConfiguration,
                commandKeyLabels: model.settings.commandKeyLabels
            ) { destination in
                switch destination {
                case .page(let page): model.mainPage = page
                case .capture(let action): pendingCapture = action
                case .pin(let id, _):
                    if let entry = pinTarget, entry.id == id { model.studio.togglePin(entry) }
                }
            }
        }
        .sheet(isPresented: $model.showsMeetingSetup) {
            if let folder = model.libraryLocation.folder {
                MeetingSetupSheet(studio: model.studio, canRecord: model.canStartMemo, folder: folder)
            }
        }
        .sheet(item: $audioImport) { item in
            MeetingSetupSheet(
                studio: model.studio, canRecord: model.canStartMemo, folder: item.folder, importedFile: item.url)
        }
        .sheet(isPresented: Binding(get: { model.studio.videoExportProgress != nil }, set: { _ in })) {
            VStack(alignment: .leading, spacing: Spacing.md) {
                Text("Exporting Video with Captions").font(.headline)
                ProgressView(value: model.studio.videoExportProgress ?? 0)
                    .accessibilityLabel("Video export progress")
                HStack {
                    Spacer()
                    Button(model.studio.cancellingVideoExport ? "Cancelling…" : "Cancel") {
                        model.studio.cancelCaptionedVideoExport()
                    }
                    .keyboardShortcut(.cancelAction)
                    .disabled(model.studio.cancellingVideoExport)
                }
            }
            .padding(Spacing.xl)
            .frame(width: 360)
            .interactiveDismissDisabled()
        }
        .sheet(isPresented: $model.showsQuickGuideTour) {
            QuickGuideTour(model: model)
        }
        .onAppear {
            model.studio.refresh()
            if model.openLiveStudioRequested {
                showsLive = model.studio.liveTitle != nil
                model.openLiveStudioRequested = false
            }
        }
        .onChange(of: model.openLiveStudioRequested) { _, requested in
            guard requested else { return }
            showsLive = model.studio.liveTitle != nil
            model.openLiveStudioRequested = false
        }
        .onChange(of: model.libraryLocation.root) { model.studio.refresh() }
        .onChange(of: model.studio.lastPublishedRecordingID) { _, id in
            guard let id, let entry = model.studio.entries.first(where: { $0.id == id }) else { return }
            let filter = model.studio.recordingFilter
            let next = filter.revealing(entry)
            if next != filter { model.studio.recordingFilter = next }
        }
        .onChange(of: model.libraryLocation.revision) {
            if model.mainPage == .studio && !model.studio.playing && !model.studio.isBusy { model.studio.refresh() }
        }
        .onChange(of: model.mainPage) { _, page in
            if page != .studio { showsLive = false }
            if page == .studio && !model.studio.playing && !model.studio.isBusy { model.studio.refresh() }
        }
        .onChange(of: model.studio.phase) { previous, phase in
            if case .recording = phase {
                if case .paused = previous { return }
                showsLive = model.mainPage == .studio
            } else if phase == .idle {
                showsLive = false
            }
        }
    }

    private var canCapture: Bool {
        model.canStartStudioFromMenu && model.studio.libraryAvailable
    }

    private var pinTarget: MemoEntry? {
        model.mainPage == .studio && !showsLive ? model.studio.selectedPinTarget : nil
    }

    private func startPendingCapture() {
        guard let pendingCapture else { return }
        self.pendingCapture = nil
        start(pendingCapture)
    }

    private func start(_ action: StudioCaptureAction) {
        guard canCapture else { return }
        model.mainPage = .studio
        switch action {
        case .memo:
            model.studio.start(speakers: detectSpeakers)
        case .meeting:
            model.showsMeetingSetup = true
        case .screen:
            model.studio.startScreenRecording()
        }
    }

    private func importAudio() {
        guard canCapture, let folder = model.libraryLocation.folder else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        if panel.runModal() == .OK, let url = panel.url {
            audioImport = AudioImport(url: url, folder: folder)
        }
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
            StudioPage(
                studio: model.studio, canRecord: canCapture, showsLive: showsLive,
                automaticSummaries: model.settings.values.automaticSummaries,
                speechSettings: model.settings.values,
                start: start, importAudio: importAudio, detectSpeakers: $detectSpeakers,
                openStorage: { model.mainPage = .storage },
                openModels: { model.mainPage = .models })
        case .general: GeneralPage(model: model)
        case .storage:
            SettingsForm(page: .storage) {
                StudioLibrarySettings(location: model.libraryLocation, busy: model.isAudioBusy)
                LibraryDictionarySettings(dictionary: model.dictionary)
                SpokenSnippetSyncSettings(sync: model.snippetSync)
            }
        case .keys: KeysPage(model: model)
        case .dictionary: DictionaryPage(dictionary: model.dictionary, snippetSync: model.snippetSync)
        case .history:
            HistoryPage(
                wiring: model.history, dictionary: model.dictionary, openGuide: { model.mainPage = .guide },
                reinsert: model.reinsertFromHistory,
                insertionBusy: model.isAudioBusy)
        case .sounds: SoundsPage(model: model)
        case .models: ModelsPage(model: model)
        case .pipeline: DictationPipelinePage(model: model)
        case .privacy: PrivacyPage(model: model)
        case .about: AboutPage(model: model)
        }
    }
}

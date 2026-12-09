// HistoryPage.swift
// The History page of the main window: a searchable list of transcripts with
// delivery filters, quick actions and retention controls.

import AppKit
import ReechoCore
import SwiftUI

struct HistoryPage: View {
    /// The most rows the list shows; older ones are reached by searching.
    static let listLimit = 500

    @Bindable var wiring: HistoryWiring
    let dictionary: DictionaryWiring
    let openGuide: () -> Void
    let reinsert: (HistoryEntry) -> Void
    let insertionBusy: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var query = ""
    @State private var filter = HistoryFilter.all
    @State private var selection: HistoryEntry.ID?
    @State private var confirmingDeleteAll = false
    @State private var dictionarySource: HistoryEntry?
    @State private var correctionSource: HistoryEntry?

    private var isRefining: Bool { !HistorySearch.terms(of: query).isEmpty || filter != .all }

    var body: some View {
        // Reading the revision makes the list query again after every change to the store.
        let _ = wiring.history.revision
        let entries = wiring.history.entries(matching: query, filter: filter, limit: Self.listLimit)
        let selected = entries.first { $0.id == selection }
        Group {
            if entries.isEmpty {
                if !isRefining {
                    LibraryEmptyState(
                        title: wiring.retention == .nothing ? "History Is Off" : "Your words will find their way here.",
                        symbol: MainPage.history.symbolName,
                        message: wiring.retention == .nothing
                            ? "Choose how long to keep future dictations from the toolbar."
                            : "Dictate anywhere. Reecho keeps a copy on this Mac, even if it couldn’t paste."
                    ) {
                        if wiring.retention != .nothing {
                            Button("Try Dictation", action: openGuide)
                        }
                    }
                } else {
                    LibraryEmptyState(
                        title: "No matching dictations", symbol: "magnifyingglass",
                        message: "Try another word or reset the search and filter."
                    ) {
                        Button("Reset Results") {
                            query = ""
                            filter = .all
                        }
                    }
                }
            } else {
                List(selection: $selection) {
                    ForEach(entries) { entry in
                        HistoryRow(entry: entry)
                            .modifier(
                                RowCopyAction(
                                    title: "Copy Transcript", target: String(entry.text.prefix(60)),
                                    isSelected: entry.id == selection
                                ) { Clipboard.copy(entry.text) }
                            )
                            .contextMenu { actions(entry) }
                            .tag(entry.id)
                            .swipeActions(allowsFullSwipe: false) {
                                Button("Delete", role: .destructive) { wiring.history.delete(entry.id) }
                            }
                    }
                }
                .listStyle(.inset)
                .onDeleteCommand {
                    if let selected { wiring.history.delete(selected.id) }
                }
                .onCopyCommand { selected.map { [NSItemProvider(object: $0.text as NSString)] } ?? [] }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let error = wiring.openError ?? wiring.history.lastError {
                Label("History isn’t being saved. \(error)", systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .padding(Spacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.bar)
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.85), value: filter)
        .searchable(text: $query, prompt: "Search dictations")
        .onChange(of: entries.map(\.id)) { _, ids in
            if let selection, !ids.contains(selection) { self.selection = nil }
        }
        .toolbar {
            ToolbarItem {
                Menu {
                    Picker("Show", selection: $filter) {
                        Text("All Dictations").tag(HistoryFilter.all)
                        Text("Inserted").tag(HistoryFilter.inserted)
                        Text("Not Inserted").tag(HistoryFilter.notInserted)
                    }
                    .pickerStyle(.inline)
                    Divider()
                    if let selected {
                        actions(selected)
                        Divider()
                    }
                    Picker("Keep", selection: $wiring.retention) {
                        ForEach(HistoryRetention.choices, id: \.self) { Text($0.title).tag($0) }
                    }
                    Button("Delete All…", role: .destructive) { confirmingDeleteAll = true }
                        .disabled(!isRefining && entries.isEmpty && wiring.history.lastTranscript == nil)
                } label: {
                    Label(
                        "History Actions",
                        systemImage: filter == .all ? "ellipsis.circle" : "line.3.horizontal.decrease.circle.fill")
                }
                .help("History actions, delivery filter, and retention")
            }
        }
        .confirmationDialog("Delete all transcripts?", isPresented: $confirmingDeleteAll) {
            Button("Delete All Transcripts", role: .destructive) { wiring.history.deleteAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                !isRefining
                    ? "This removes every transcript from History on this Mac."
                    : "This removes every transcript, including those outside these results.")
        }
        .alert(
            "Couldn’t Re-insert Transcript",
            isPresented: Binding(
                get: { wiring.reinsertionError != nil }, set: { if !$0 { wiring.reinsertionError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(wiring.reinsertionError ?? "")
        }
        .sheet(item: $dictionarySource) { entry in
            DictionaryEntryEditor(
                entry: DictionaryEntry(term: ""), isNew: true,
                suggestions: DictionaryEntry.suggestedTerms(in: entry.text), save: dictionary.save
            )
            .safeAreaInset(edge: .top, spacing: 0) {
                if dictionary.openError != nil {
                    DictionaryPersistenceWarning()
                }
            }
        }
        .sheet(item: $correctionSource) { entry in
            ReviewCorrectionSheet(original: entry.text, dictionary: dictionary)
                .safeAreaInset(edge: .top, spacing: 0) {
                    if dictionary.openError != nil {
                        DictionaryPersistenceWarning()
                    }
                }
        }
    }

    @ViewBuilder
    private func actions(_ entry: HistoryEntry) -> some View {
        Button("Copy Transcript", systemImage: "doc.on.doc") { Clipboard.copy(entry.text) }
        Button("Re-insert Transcript", systemImage: "arrow.turn.down.left") { reinsert(entry) }
            .disabled(insertionBusy)
        Button("Add Word to Dictionary…", systemImage: "character.book.closed") { dictionarySource = entry }
        Button("Review Correction…", systemImage: "text.magnifyingglass") { correctionSource = entry }
        Button("Delete", systemImage: "trash", role: .destructive) { wiring.history.delete(entry.id) }
    }
}

private struct HistoryRow: View {
    let entry: HistoryEntry
    @State private var appIcon: NSImage?
    @State private var appName: String?

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.sm) {
            Group {
                if let appIcon {
                    Image(nsImage: appIcon).resizable().scaledToFit()
                } else {
                    Image(systemName: "text.bubble").font(.system(size: 15)).foregroundStyle(.tint)
                }
            }
            .frame(width: 32, height: 32)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.xxs) {
                    if let appName {
                        Text(appName).fontWeight(.medium)
                        Text("·").accessibilityHidden(true)
                    }
                    TimelineView(.everyMinute) { timeline in
                        Text(HistoryTimestamp.label(for: entry.createdAt, relativeTo: timeline.date))
                            .accessibilityLabel(entry.createdAt.formatted(date: .abbreviated, time: .shortened))
                    }
                    Text("·").accessibilityHidden(true)
                    let count = entry.wordCount
                    Text(count == 1 ? "1 word" : "\(count) words")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                Text(entry.text).textSelection(.enabled).lineLimit(6)
                if entry.delivery == .failed || entry.delivery == .interrupted {
                    Label("Not inserted", systemImage: "arrow.uturn.backward")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .help(entry.detail ?? "This transcript didn’t reach an app.")
                }
            }
        }
        .padding(.vertical, Spacing.sm)
        .task(id: entry.targetApp) {
            let workspace = NSWorkspace.shared
            appName = entry.targetApp
            appIcon = nil
            if let bundleID = entry.targetApp, let url = workspace.urlForApplication(withBundleIdentifier: bundleID) {
                appIcon = workspace.icon(forFile: url.path)
                appName = FileManager.default.displayName(atPath: url.path)
            }
        }
    }
}

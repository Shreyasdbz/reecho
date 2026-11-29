// HistoryPage.swift
// The History page of the main window: a searchable list of transcripts with
// copy and delete, delete all, and the retention setting, all in the
// window's toolbar and context menus. The queries and the rules are in
// ReechoCore/Storage.

import ReechoCore
import SwiftUI

struct HistoryPage: View {
    /// The most rows the list shows; older ones are reached by searching.
    static let listLimit = 500

    @Bindable var wiring: HistoryWiring
    let openGuide: () -> Void
    @State private var query = ""
    @State private var confirmingDeleteAll = false

    var body: some View {
        // Reading the revision makes the list query again after every change to the store.
        let _ = wiring.history.revision
        let entries = wiring.history.entries(matching: query, limit: Self.listLimit)
        Group {
            if entries.isEmpty {
                if query.isEmpty {
                    LibraryEmptyState(
                        title: "No Dictations Yet", symbol: MainPage.history.symbolName,
                        message: wiring.retention == .nothing
                            ? "History is off. Choose a retention period to keep future transcripts."
                            : "Your words will be here when you need them again, even if they didn’t paste."
                    ) {
                        if wiring.retention != .nothing {
                            Button("Try Dictation", action: openGuide)
                        }
                    }
                } else {
                    LibraryEmptyState(
                        title: "No matching dictations", symbol: "magnifyingglass",
                        message: "Try another word or clear your search."
                    ) {
                        Button("Clear Search") { query = "" }
                    }
                }
            } else {
                List {
                    ForEach(entries) { entry in
                        HistoryRow(entry: entry)
                            .contextMenu {
                                Button("Copy") { wiring.copy(entry.text) }
                                Button("Delete", role: .destructive) { wiring.history.delete(entry.id) }
                            }
                            .swipeActions(allowsFullSwipe: false) {
                                Button("Delete", role: .destructive) { wiring.history.delete(entry.id) }
                            }
                    }
                }
                .listStyle(.inset)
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
        .searchable(text: $query, prompt: "Search")
        .toolbar {
            ToolbarItem {
                Picker("Keep", selection: $wiring.retention) {
                    ForEach(HistoryRetention.choices, id: \.self) { Text($0.title).tag($0) }
                }
                .help("How long transcripts are kept")
            }
            ToolbarItem {
                Button("Delete All…", systemImage: "trash") { confirmingDeleteAll = true }
                    .disabled(entries.isEmpty && query.isEmpty && wiring.history.lastTranscript == nil)
                    .help("Delete all transcripts")
            }
        }
        .confirmationDialog("Delete all transcripts?", isPresented: $confirmingDeleteAll) {
            Button("Delete All Transcripts", role: .destructive) { wiring.history.deleteAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                query.isEmpty
                    ? "This removes every transcript from History on this Mac."
                    : "This removes every transcript, including those outside your search.")
        }
    }
}

private struct HistoryRow: View {
    let entry: HistoryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(entry.text).textSelection(.enabled).lineLimit(6)
            Text(caption).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, Spacing.xxs)
    }

    private var caption: String {
        let date = entry.createdAt.formatted(date: .abbreviated, time: .shortened)
        let status: String? =
            switch entry.delivery {
            case .pending, .inserted: nil
            case .failed: entry.detail ?? "Not inserted"
            case .interrupted: "Not inserted"
            }
        return [date, entry.targetApp, status].compactMap { $0 }.joined(separator: " · ")
    }
}

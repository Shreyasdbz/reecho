// HistoryWindow.swift
// The history window: a searchable list of transcripts with copy and delete,
// delete all, and the retention setting. Plain on purpose; the queries and
// the rules are in ReechoCore/Storage.

import ReechoCore
import SwiftUI

struct HistoryWindow: View {
    static let windowID = "history"
    /// The most rows the list shows; older ones are reached by searching.
    static let listLimit = 500

    @Bindable var wiring: HistoryWiring
    @State private var query = ""
    @State private var confirmingDeleteAll = false

    var body: some View {
        // Reading the revision makes the list query again after every change to the store.
        let _ = wiring.history.revision
        let entries = wiring.history.entries(matching: query, limit: Self.listLimit)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Search transcripts", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("history-search")
                Picker("Keep", selection: $wiring.retention) {
                    ForEach(HistoryRetention.choices, id: \.self) { Text($0.title).tag($0) }
                }
                .fixedSize()
                Button("Delete All…") { confirmingDeleteAll = true }
                    .disabled(entries.isEmpty && query.isEmpty && wiring.history.lastTranscript == nil)
            }
            if let error = wiring.openError ?? wiring.history.lastError {
                Text("History is not being saved: \(error)").foregroundStyle(.red)
            }
            if wiring.retention == .nothing {
                Text(
                    "Nothing is kept once it is inserted. A transcript that could not be inserted stays until the next one."
                )
                .foregroundStyle(.secondary)
            }
            if entries.isEmpty {
                Text(query.isEmpty ? "No transcripts" : "No transcripts match")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(entries) { entry in
                    HistoryRow(
                        entry: entry, copy: { wiring.copy(entry.text) }, delete: { wiring.history.delete(entry.id) })
                }
            }
            Text(
                entries.count == Self.listLimit
                    ? "Showing the newest \(Self.listLimit) transcripts. Search to find older ones."
                    : entries.count == 1 ? "1 transcript" : "\(entries.count) transcripts"
            )
            .foregroundStyle(.secondary)
        }
        .padding()
        .frame(minWidth: 520, minHeight: 360)
        .confirmationDialog("Delete every transcript?", isPresented: $confirmingDeleteAll) {
            Button("Delete All", role: .destructive) { wiring.history.deleteAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone.")
        }
    }
}

private struct HistoryRow: View {
    let entry: HistoryEntry
    let copy: () -> Void
    let delete: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.text)
                    .textSelection(.enabled)
                    .lineLimit(6)
                Text(caption).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Copy", action: copy)
            Button("Delete", role: .destructive, action: delete)
        }
        .padding(.vertical, 2)
    }

    private var caption: String {
        let date = entry.createdAt.formatted(date: .abbreviated, time: .standard)
        let status =
            switch entry.delivery {
            case .pending: "Being inserted"
            case .inserted: "Inserted"
            case .failed: entry.detail ?? "Not inserted"
            case .interrupted: "Not inserted: Reecho quit before it finished"
            }
        return [date, status, entry.targetApp].compactMap { $0 }.joined(separator: " · ")
    }
}

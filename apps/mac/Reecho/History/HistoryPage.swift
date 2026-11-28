// HistoryPage.swift
// The History page of the main window: a searchable list of transcripts with
// copy and delete, delete all, and the retention setting. The queries and
// the rules are in ReechoCore/Storage.

import ReechoCore
import SwiftUI

struct HistoryPage: View {
    /// The most rows the list shows; older ones are reached by searching.
    static let listLimit = 500

    @Bindable var wiring: HistoryWiring
    @State private var query = ""
    @State private var confirmingDeleteAll = false

    var body: some View {
        // Reading the revision makes the list query again after every change to the store.
        let _ = wiring.history.revision
        let entries = wiring.history.entries(matching: query, limit: Self.listLimit)
        PageScaffold(page: .history, scrolls: false) {
            VStack(alignment: .leading, spacing: Spacing.md) {
                HStack(spacing: Spacing.md) {
                    searchField
                    Picker("Keep", selection: $wiring.retention) {
                        ForEach(HistoryRetention.choices, id: \.self) { Text($0.title).tag($0) }
                    }
                    .fixedSize()
                    Button("Delete All…") { confirmingDeleteAll = true }
                        .buttonStyle(.reechoDestructive)
                        .disabled(entries.isEmpty && query.isEmpty && wiring.history.lastTranscript == nil)
                }
                if let error = wiring.openError ?? wiring.history.lastError {
                    StatusMark(kind: .bad, text: "History is not being saved: \(error)")
                }
                if wiring.retention == .nothing {
                    Text(
                        "Nothing is kept once it is inserted. A transcript that could not be inserted stays "
                            + "until the next one."
                    )
                    .textStyle(TypeScale.callout, Palette.textSecondary)
                }
                if entries.isEmpty {
                    EmptyState(
                        symbol: query.isEmpty ? MainPage.history.symbolName : "magnifyingglass",
                        title: query.isEmpty ? "No transcripts" : "No transcripts match",
                        detail: query.isEmpty
                            ? "What you dictate appears here, so you can copy it again."
                            : "Try fewer or different words.")
                } else {
                    ScrollView {
                        Card {
                            LazyVStack(spacing: 0) {
                                ForEach(entries) { entry in
                                    if entry.id != entries.first?.id { RowDivider() }
                                    HistoryRow(
                                        entry: entry, copy: { wiring.copy(entry.text) },
                                        delete: { wiring.history.delete(entry.id) })
                                }
                            }
                        }
                        .padding(.bottom, Spacing.xs)
                        .padding(.horizontal, Spacing.xxs)
                    }
                    Text(
                        entries.count == Self.listLimit
                            ? "Showing the newest \(Self.listLimit) transcripts. Search to find older ones."
                            : entries.count == 1 ? "1 transcript" : "\(entries.count) transcripts"
                    )
                    .textStyle(TypeScale.caption, Palette.textTertiary)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .confirmationDialog("Delete every transcript?", isPresented: $confirmingDeleteAll) {
            Button("Delete All", role: .destructive) { wiring.history.deleteAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone.")
        }
    }

    private var searchField: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color(Palette.textTertiary))
                .accessibilityHidden(true)
            TextField("Search transcripts", text: $query)
                .textFieldStyle(.plain)
                .font(.token(TypeScale.body))
                .accessibilityIdentifier("history-search")
        }
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, Spacing.xs + Spacing.xxs)
        .background(Color(Palette.surface), in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous).strokeBorder(Color(Palette.separator)))
    }
}

private struct HistoryRow: View {
    let entry: HistoryEntry
    let copy: () -> Void
    let delete: () -> Void
    @State private var hovered = false
    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(entry.text)
                    .textStyle(TypeScale.body)
                    .textSelection(.enabled)
                    .lineLimit(6)
                Text(caption).textStyle(TypeScale.caption, Palette.textTertiary)
            }
            Spacer(minLength: Spacing.sm)
            // Always present for VoiceOver and the keyboard; shown to the pointer on hover.
            HStack(spacing: Spacing.xs) {
                IconButton(symbol: copied ? "checkmark" : "doc.on.doc", label: "Copy") {
                    copy()
                    copied = true
                }
                IconButton(symbol: "trash", label: "Delete", color: Palette.danger, action: delete)
            }
            .opacity(hovered ? 1 : 0.35)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .background(hovered ? Color(Palette.surfaceSunken).opacity(0.5) : .clear)
        .onHover {
            hovered = $0
            if !$0 { copied = false }
        }
    }

    private var caption: String {
        let date = entry.createdAt.formatted(date: .abbreviated, time: .shortened)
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

/// A small square button with a symbol.
private struct IconButton: View {
    let symbol: String
    let label: String
    var color = Palette.textSecondary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.token(TypeScale.callout))
                .foregroundStyle(Color(color))
                .frame(width: Spacing.xl, height: Spacing.xl)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

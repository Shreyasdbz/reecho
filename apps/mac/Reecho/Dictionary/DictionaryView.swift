// DictionaryView.swift
// The Dictionary page and its shared word editor, with native list and toolbar actions.

import AppKit
import ReechoCore
import SwiftUI
import UniformTypeIdentifiers

struct DictionaryView: View {
    @Bindable var dictionary: DictionaryWiring
    let snippets: SpokenSnippetStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection: Set<DictionaryEntry.ID> = []
    @State private var filter = DictionaryFilter.all
    @State private var draft: Draft?
    @State private var isImporting = false
    @State private var isExporting = false
    @State private var importSummary: String?
    @State private var showsSnippets = false

    private struct Draft: Identifiable {
        let entry: DictionaryEntry
        let isNew: Bool
        var id: DictionaryEntry.ID { entry.id }
    }

    private var isRefining: Bool { !HistorySearch.terms(of: dictionary.query).isEmpty || filter != .all }

    var body: some View {
        let entries = dictionary.entries.filter(filter.includes)
        let selected = entries.filter { selection.contains($0.id) }
        Group {
            if entries.isEmpty {
                if !isRefining {
                    LibraryEmptyState(
                        title: "Make it sound like you.", symbol: MainPage.dictionary.symbolName,
                        message: "Start with a name like Saoirse, a bit of jargon, or a phrase you say every day."
                    ) {
                        HStack {
                            Button("Add Word", action: addWord)
                            Button("Import…") { isImporting = true }
                        }
                    }
                } else {
                    LibraryEmptyState(
                        title: "No matching words", symbol: "magnifyingglass",
                        message: "Try another spelling or reset the search and filter."
                    ) {
                        Button("Reset Results") {
                            dictionary.query = ""
                            filter = .all
                        }
                    }
                }
            } else {
                words(entries, selected: selected)
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.85), value: filter)
        .onChange(of: entries.map(\.id)) { _, ids in selection.formIntersection(ids) }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                if dictionary.openError != nil {
                    DictionaryPersistenceWarning()
                }
                HStack(spacing: Spacing.md) {
                    Text(
                        "Add a word for a name like Saoirse. Use a snippet for reusable text, like an email signature."
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Snippets…", systemImage: "text.append") { showsSnippets = true }
                        .help("Manage spoken snippets")
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.sm)
                Divider()
            }
            .background(.background)
        }
        .searchable(text: $dictionary.query, prompt: "Search words")
        .toolbar {
            ToolbarItem {
                Menu {
                    Picker("Show", selection: $filter) {
                        Text("All Words").tag(DictionaryFilter.all)
                        Text("With Sounds Like").tag(DictionaryFilter.alternateSpellings)
                        Text("With Replacements").tag(DictionaryFilter.replacements)
                    }
                } label: {
                    Label(
                        "Filter Words",
                        systemImage: filter == .all
                            ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }
                .help("Filter by how a word is customized")
            }
            ToolbarItem {
                Menu {
                    if !selected.isEmpty {
                        actions(selected)
                        Divider()
                    }
                    Button("Import…") { isImporting = true }
                    Button("Export…") { isExporting = true }
                } label: {
                    Label("Dictionary Actions", systemImage: "ellipsis.circle")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Add Word", systemImage: "plus", action: addWord)
                    .keyboardShortcut("n")
                    .help("Add a name or term to your dictionary")
            }
        }
        .sheet(isPresented: $showsSnippets) {
            SpokenSnippetsSheet(store: snippets)
        }
        .sheet(item: $draft) { draft in
            DictionaryEntryEditor(entry: draft.entry, isNew: draft.isNew) { entry in
                if let problem = dictionary.save(entry) { return problem }
                if draft.isNew {
                    dictionary.query = ""
                    filter = .all
                    selection = [entry.id]
                }
                return nil
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json, .commaSeparatedText, .plainText]) {
            guard case .success(let url) = $0 else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            importSummary = dictionary.importFile(at: url)
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
        .fileExporter(
            isPresented: $isExporting, document: DictionaryDocument(data: dictionary.exportData() ?? Data()),
            contentType: .json, defaultFilename: "Reecho Dictionary"
        ) { result in
            if case .failure(let error) = result { dictionary.failure = error.localizedDescription }
        }
        .alert("Import Complete", isPresented: isPresented($importSummary)) {
            Button("OK") {}
        } message: {
            Text(importSummary ?? "")
        }
        .alert("Unable to Update Dictionary", isPresented: isPresented($dictionary.failure)) {
            Button("OK") {}
        } message: {
            Text(dictionary.failure ?? "")
        }
    }

    private func words(_ entries: [DictionaryEntry], selected: [DictionaryEntry]) -> some View {
        List(entries, selection: $selection) { entry in
            DictionaryRow(entry: entry)
                .modifier(
                    RowCopyAction(
                        title: "Copy Written Text", target: entry.term, isSelected: selection.contains(entry.id)
                    ) {
                        Clipboard.copy(entry.written)
                    }
                )
                .tag(entry.id)
        }
        .listStyle(.inset)
        .contextMenu(forSelectionType: DictionaryEntry.ID.self) { ids in
            actions(entries.filter { ids.contains($0.id) })
        } primaryAction: { ids in
            if ids.count == 1, let entry = entries.first(where: { ids.contains($0.id) }) {
                edit(entry)
            }
        }
        .onKeyPress(.return) {
            guard selected.count == 1, let entry = selected.first else { return .ignored }
            edit(entry)
            return .handled
        }
        .onDeleteCommand { dictionary.delete(Set(selected.map(\.id))) }
        .onCopyCommand {
            guard !selected.isEmpty else { return [] }
            return [NSItemProvider(object: selected.map(\.written).joined(separator: "\n") as NSString)]
        }
    }

    private func addWord() {
        draft = Draft(entry: DictionaryEntry(term: ""), isNew: true)
    }

    private func edit(_ entry: DictionaryEntry) {
        draft = Draft(entry: entry, isNew: false)
    }

    @ViewBuilder
    private func actions(_ entries: [DictionaryEntry]) -> some View {
        if entries.count == 1, let entry = entries.first {
            Button("Edit Word…", systemImage: "pencil") { edit(entry) }
        }
        if !entries.isEmpty {
            Button("Copy Written Text", systemImage: "doc.on.doc") {
                Clipboard.copy(entries.map(\.written).joined(separator: "\n"))
            }
            Button("Delete", systemImage: "trash", role: .destructive) { dictionary.delete(Set(entries.map(\.id))) }
        }
    }

    private func isPresented(_ text: Binding<String?>) -> Binding<Bool> {
        Binding {
            text.wrappedValue != nil
        } set: {
            if !$0 { text.wrappedValue = nil }
        }
    }
}

private struct DictionaryRow: View {
    let entry: DictionaryEntry

    private var symbol: String {
        if entry.replacement != nil { return "arrow.left.arrow.right" }
        if !entry.aliases.isEmpty { return "ear" }
        return "text.bubble"
    }

    var body: some View {
        HStack(
            alignment: entry.aliases.isEmpty && entry.replacement == nil ? .center : .top,
            spacing: Spacing.sm
        ) {
            Image(systemName: symbol)
                .font(.system(size: 15))
                .foregroundStyle(.tint)
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(entry.term).font(.body.weight(.medium))
                if !entry.aliases.isEmpty {
                    Label {
                        Text("Sounds like: \(entry.aliases.joined(separator: ", "))")
                    } icon: {
                        Image(systemName: "ear")
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
                if let replacement = entry.replacement {
                    Label("Writes: \(replacement)", systemImage: "arrow.turn.down.right")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, Spacing.sm)
    }
}

struct DictionaryPersistenceWarning: View {
    var body: some View {
        Label(
            "The dictionary isn’t being saved. Changes last until Reecho quits.",
            systemImage: "exclamationmark.triangle"
        )
        .font(.callout)
        .padding(Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }
}

/// The sheet that adds or edits one entry.
struct DictionaryEntryEditor: View {
    let entry: DictionaryEntry
    let isNew: Bool
    var suggestions: [String] = []
    /// Saves the entry; returns why it could not be saved.
    let save: (DictionaryEntry) -> String?

    @Environment(\.dismiss) private var dismiss
    @FocusState private var wordFocused: Bool
    @State private var term = ""
    @State private var aliases = ""
    @State private var replacement = ""
    @State private var problem: String?

    var body: some View {
        let replacementNeedsSoundsLike = editedEntry.replacementNeedsSoundsLike
        Form {
            Section {
                TextField("Word", text: $term, prompt: Text("Saoirse"))
                    .focused($wordFocused)
                if !suggestions.isEmpty {
                    Menu("Words from This Dictation") {
                        ForEach(suggestions, id: \.self) { word in
                            Button(word) {
                                term = word
                                problem = nil
                            }
                        }
                    }
                }
            } footer: {
                Text(problem ?? "Spelled the way it should appear.")
                    .foregroundStyle(problem == nil ? .secondary : Color.red)
            }
            Section {
                TextField(
                    "Sounds Like", text: $aliases, prompt: Text(replacementNeedsSoundsLike ? "Required" : "Optional"))
            } footer: {
                if replacementNeedsSoundsLike {
                    Text(
                        "Add a Sounds Like spelling that starts and ends with a letter or number, such as “dot net” for “.NET”."
                    )
                } else {
                    Text("What Reecho writes when it mishears the word, separated by commas.")
                }
            }
            Section {
                TextField("Replace With", text: $replacement, prompt: Text("Optional"))
            } footer: {
                Text("Text to insert in place of the word.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(isNew ? "Add" : "Save") { commit() }
                    .disabled(term.trimmingCharacters(in: .whitespaces).isEmpty || replacementNeedsSoundsLike)
            }
        }
        .onAppear {
            term = entry.term
            aliases = entry.aliases.joined(separator: ", ")
            replacement = entry.replacement ?? ""
            if isNew { wordFocused = true }
        }
    }

    private var editedEntry: DictionaryEntry {
        var edited = entry
        edited.term = term
        // Untouched spellings are kept as they are: an imported one may contain a comma.
        if aliases != entry.aliases.joined(separator: ", ") {
            edited.aliases = aliases.split(separator: ",").map(String.init)
        }
        edited.replacement = replacement
        return edited
    }

    private func commit() {
        let edited = editedEntry
        guard !edited.replacementNeedsSoundsLike else { return }
        problem = save(edited)
        if problem == nil { dismiss() }
    }
}

/// The export file handed to the system save panel.
struct DictionaryDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

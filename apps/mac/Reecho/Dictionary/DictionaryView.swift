// DictionaryView.swift
// The Dictionary page of the main window: the list of personal words with
// search, add, edit, delete, import and export, in the window's toolbar and
// context menus. System controls only (docs/design/design-system.md).

import ReechoCore
import SwiftUI
import UniformTypeIdentifiers

struct DictionaryView: View {
    @Bindable var dictionary: DictionaryWiring
    @State private var selection: Set<DictionaryEntry.ID> = []
    @State private var draft: DictionaryEntry?
    @State private var isImporting = false
    @State private var isExporting = false
    @State private var importSummary: String?

    var body: some View {
        Group {
            if dictionary.entries.isEmpty {
                if dictionary.query.isEmpty {
                    LibraryEmptyState(
                        title: "Words, Your Way", symbol: MainPage.dictionary.symbolName,
                        message: "Add a name like Saoirse or a term Reecho should spell your way."
                    ) {
                        Button("Add Word", action: addWord)
                    }
                } else {
                    LibraryEmptyState(
                        title: "No matching words", symbol: "magnifyingglass",
                        message: "Try another word or clear your search."
                    ) {
                        Button("Clear Search") { dictionary.query = "" }
                    }
                }
            } else {
                words
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if dictionary.openError != nil {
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
        .searchable(text: $dictionary.query, prompt: "Search")
        .toolbar {
            ToolbarItem {
                Menu {
                    Button("Import…") { isImporting = true }
                    Button("Export…") { isExporting = true }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Add Word", systemImage: "plus", action: addWord)
                    .help("Add a name or term to your dictionary")
            }
        }
        .sheet(item: $draft) { entry in
            DictionaryEntryEditor(entry: entry, isNew: !dictionary.entries.contains { $0.id == entry.id }) {
                dictionary.save($0)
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

    private var words: some View {
        Table(dictionary.entries, selection: $selection) {
            TableColumn("Word", value: \.term)
            TableColumn("Sounds Like") { Text($0.aliases.joined(separator: ", ")) }
            TableColumn("Replace With") { Text($0.replacement ?? "") }
        }
        .contextMenu(forSelectionType: DictionaryEntry.ID.self) { ids in
            if ids.count == 1 { Button("Edit…") { edit(ids) } }
            if !ids.isEmpty { Button("Delete", role: .destructive) { dictionary.delete(ids) } }
        } primaryAction: {
            edit($0)
        }
        .onDeleteCommand { dictionary.delete(selection) }
    }

    private func addWord() {
        draft = DictionaryEntry(term: "")
    }

    private func edit(_ ids: Set<DictionaryEntry.ID>) {
        draft = dictionary.entries.first { ids.contains($0.id) }
    }

    private func isPresented(_ text: Binding<String?>) -> Binding<Bool> {
        Binding {
            text.wrappedValue != nil
        } set: {
            if !$0 { text.wrappedValue = nil }
        }
    }
}

/// The sheet that adds or edits one entry.
struct DictionaryEntryEditor: View {
    let entry: DictionaryEntry
    let isNew: Bool
    /// Saves the entry; returns why it could not be saved.
    let save: (DictionaryEntry) -> String?

    @Environment(\.dismiss) private var dismiss
    @State private var term = ""
    @State private var aliases = ""
    @State private var replacement = ""
    @State private var problem: String?

    var body: some View {
        Form {
            Section {
                TextField("Word", text: $term, prompt: Text("Saoirse"))
            } footer: {
                Text(problem ?? "Spelled the way it should appear.")
                    .foregroundStyle(problem == nil ? .secondary : Color.red)
            }
            Section {
                TextField("Sounds Like", text: $aliases, prompt: Text("Optional"))
            } footer: {
                Text("What Reecho writes when it mishears the word, separated by commas.")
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
                    .disabled(term.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .onAppear {
            term = entry.term
            aliases = entry.aliases.joined(separator: ", ")
            replacement = entry.replacement ?? ""
        }
    }

    private func commit() {
        var edited = entry
        edited.term = term
        // Untouched spellings are kept as they are: an imported one may contain a comma.
        if aliases != entry.aliases.joined(separator: ", ") {
            edited.aliases = aliases.split(separator: ",").map(String.init)
        }
        edited.replacement = replacement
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

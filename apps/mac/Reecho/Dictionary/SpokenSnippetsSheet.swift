// The Dictionary sheet for managing and previewing local spoken snippets.

import ReechoCore
import SwiftUI

struct SpokenSnippetsSheet: View {
    let store: SpokenSnippetStore
    @Environment(\.dismiss) private var dismiss
    @State private var snippets: [SpokenSnippet] = []
    @State private var draft: SpokenSnippet?
    @State private var removal: SpokenSnippet?
    @State private var problem: String?
    @State private var canEdit = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let binding = Binding($draft) {
                editor(binding)
            } else {
                list
            }
            if let problem {
                Text(problem).font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(width: 480)
        .onAppear {
            do {
                snippets = try store.entries()
                canEdit = true
            } catch {
                problem = "Your snippets couldn’t be opened."
            }
        }
        .confirmationDialog(
            "Delete this snippet?",
            isPresented: Binding(
                get: { removal != nil },
                set: { if !$0 { removal = nil } }
            ),
            titleVisibility: .visible, presenting: removal
        ) { snippet in
            Button("Delete Snippet", role: .destructive) {
                persist(snippets.filter { $0.id != snippet.id })
            }
        } message: { snippet in
            Text("“\(snippet.name)” will no longer expand when you dictate.")
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Spoken Snippets").font(.headline)
            Text("In a separate dictation, say “Insert snippet” followed by the snippet’s name.")
                .foregroundStyle(.secondary)
            if snippets.isEmpty {
                Text("No snippets yet").foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 110)
            } else {
                List(snippets.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) { snippet in
                    HStack {
                        Button(snippet.name) {
                            problem = nil
                            draft = snippet
                        }
                        .buttonStyle(.link)
                        .accessibilityHint("Opens the snippet editor")
                        .help("Edit \(snippet.name)")
                        Spacer()
                        Button("Delete \(snippet.name)", systemImage: "trash") { removal = snippet }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                    }
                }
                .frame(height: 160)
            }
            HStack {
                Button("Add Snippet", systemImage: "plus") {
                    problem = nil
                    draft = SpokenSnippet()
                }
                .disabled(!canEdit)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
    }

    private func editor(_ snippet: Binding<SpokenSnippet>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            let value = snippet.wrappedValue
            let name = value.name.trimmingCharacters(in: .whitespacesAndNewlines)
            Text(snippets.contains { $0.id == value.id } ? "Edit Snippet" : "New Snippet")
                .font(.headline)
            Text("Name").accessibilityHidden(true)
            TextField("Name", text: snippet.name, prompt: Text("Email signature"))
                .accessibilityLabel("Name")
            Text("Say “Insert snippet \(name.isEmpty ? "email signature" : name)” on its own.")
                .font(.callout).foregroundStyle(.secondary)
            Text("Text to Insert").accessibilityHidden(true)
            TextEditor(text: snippet.text)
                .accessibilityLabel("Text to Insert")
                .font(.body)
                .frame(height: 96)
                .border(.quaternary)
            DisclosureGroup("Preview") {
                ScrollView {
                    Text(verbatim: value.text.isEmpty ? "Your saved text will appear here." : value.text)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(6)
                }
                .frame(height: 84)
            }
            HStack {
                Spacer()
                Button("Cancel") {
                    problem = nil
                    draft = nil
                }
                .keyboardShortcut(.cancelAction)
                Button("Save") {
                    let next = snippets.filter { $0.id != value.id } + [value]
                    persist(next)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(value.name.isEmpty || value.text.isEmpty)
            }
        }
    }

    private func persist(_ next: [SpokenSnippet]) {
        do {
            try store.save(next)
            snippets = try store.entries()
            draft = nil
            problem = nil
        } catch let error as SpokenSnippet.ValidationError {
            problem = error.localizedDescription
        } catch {
            problem = "Your changes couldn’t be saved."
        }
    }
}

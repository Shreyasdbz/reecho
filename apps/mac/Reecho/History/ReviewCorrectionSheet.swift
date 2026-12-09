// Reviews a spelling change without monitoring other apps or editing History.

import ReechoCore
import SwiftUI

struct ReviewCorrectionSheet: View {
    let original: String
    let dictionary: DictionaryWiring
    @Environment(\.dismiss) private var dismiss
    @State private var corrected = ""
    @State private var problem: String?
    @State private var conflict: DictionaryEntry?

    var body: some View {
        let suggestion = CorrectionSuggestion.entry(original: original, corrected: corrected)
        VStack(alignment: .leading, spacing: 12) {
            Text("Review Correction").font(.headline)
            Text("Paste the corrected dictation. If Reecho finds a spelling change, you can add it to Dictionary.")
                .foregroundStyle(.secondary)
            Text("Original Dictation")
            ScrollView {
                Text(verbatim: original)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 56)
            Text("Corrected Dictation").accessibilityHidden(true)
            TextEditor(text: $corrected)
                .accessibilityLabel("Corrected Dictation")
                .frame(height: 96)
                .border(.quaternary)
            if let suggestion, let originalWord = suggestion.aliases.first {
                LabeledContent("Reecho Wrote", value: originalWord)
                LabeledContent("Write Instead", value: suggestion.term)
            } else if !corrected.isEmpty {
                Text("No single spelling correction found.")
                    .foregroundStyle(.secondary)
            }
            if let problem {
                Text(problem).foregroundStyle(.secondary)
            }
            if let conflict, let alias = suggestion?.aliases.first {
                Text("Dictionary already writes ‘\(alias)’ as ‘\(conflict.written)’.")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(conflict == nil ? "Add to Dictionary" : "Replace") {
                    guard let suggestion else { return }
                    save(suggestion)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(suggestion == nil)
            }
        }
        .padding(20)
        .frame(width: 480)
        .onChange(of: corrected) { _, value in
            problem = nil
            conflict = nil
            guard let suggestion = CorrectionSuggestion.entry(original: original, corrected: value) else { return }
            do {
                conflict = CorrectionSuggestion.conflict(for: suggestion, in: try dictionary.store.allEntries())
            } catch {
                problem = String(describing: error)
            }
        }
    }

    private func save(_ suggestion: DictionaryEntry) {
        problem = nil
        do {
            let entries = try dictionary.store.allEntries()
            let currentConflict = CorrectionSuggestion.conflict(for: suggestion, in: entries)
            guard currentConflict == conflict else {
                conflict = currentConflict
                return
            }
            guard let updates = CorrectionSuggestion.updates(for: suggestion, in: entries) else {
                problem = "This spelling can’t be replaced without changing another Dictionary rule."
                return
            }
            for entry in updates.saves {
                if let error = dictionary.save(entry) {
                    problem = error
                    return
                }
            }
            if let error = dictionary.removeCorrectionClaims(updates.removals) {
                problem = error
                return
            }
            dismiss()
        } catch {
            problem = String(describing: error)
        }
    }
}

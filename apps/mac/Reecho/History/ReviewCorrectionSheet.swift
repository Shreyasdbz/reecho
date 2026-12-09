// Reviews a spelling change without monitoring other apps or editing History.

import ReechoCore
import SwiftUI

struct ReviewCorrectionSheet: View {
    let original: String
    let save: (DictionaryEntry) -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var corrected = ""
    @State private var problem: String?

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
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Add to Dictionary") {
                    guard let suggestion else { return }
                    problem = save(suggestion)
                    if problem == nil { dismiss() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(suggestion == nil)
            }
        }
        .padding(20)
        .frame(width: 480)
        .onChange(of: corrected) { _, _ in problem = nil }
    }
}

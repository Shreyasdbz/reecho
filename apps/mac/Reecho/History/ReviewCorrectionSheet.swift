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
    @State private var reviewedSuggestion: DictionaryEntry?
    @State private var replacement: String?
    @State private var destinationProblem: String?

    var body: some View {
        let state = CorrectionSuggestion.reviewState(original: original, corrected: corrected)
        VStack(alignment: .leading, spacing: 12) {
            Text("Review Correction").font(.headline)
            guidance("Paste the full dictation with one spelling corrected. This won’t change the original in History.")
            Text("Original Dictation")
            ScrollView {
                Text(verbatim: original)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 44)
            Text("Corrected Dictation").accessibilityHidden(true)
            TextEditor(text: $corrected)
                .accessibilityLabel("Corrected Dictation")
                .frame(height: 72)
                .border(.quaternary)
            switch state {
            case .awaitingText:
                EmptyView()
            case .unchanged:
                guidance("Nothing changed. Correct one spelling above, or cancel to keep Dictionary as it is.")
            case .unsupported:
                guidance(
                    "Reecho couldn’t find one spelling change it can learn. Try correcting just one name or term, or add it directly in Dictionary. Rewrites aren’t learned."
                )
            case .suggestion(let draft):
                let suggestion = reviewedSuggestion ?? draft
                if let originalWord = suggestion.aliases.first {
                    if let conflict, let replacement, destinationProblem == nil {
                        guidance(
                            "Replace changes “\(originalWord)” in the Dictionary rule “\(conflict.term)” from “\(conflict.written)” to “\(replacement)”. Other spellings keep their results."
                        )
                    } else {
                        LabeledContent("Reecho Wrote", value: originalWord)
                        LabeledContent("Write Instead", value: replacement ?? suggestion.term)
                    }
                }
            }
            if let problem {
                guidance(problem)
            }
            if let destinationProblem {
                guidance(destinationProblem)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(conflict == nil ? "Add to Dictionary" : "Replace") {
                    save()
                }
                .keyboardShortcut(conflict == nil ? .defaultAction : nil)
                .disabled(replacement == nil || destinationProblem != nil)
            }
        }
        .padding(20)
        .frame(width: 480)
        .onChange(of: corrected) { _, value in
            problem = nil
            conflict = nil
            reviewedSuggestion = nil
            replacement = nil
            destinationProblem = nil
            guard CorrectionSuggestion.entry(original: original, corrected: value) != nil else { return }
            do {
                let entries = try dictionary.store.allEntries()
                if let suggestion = CorrectionSuggestion.entry(original: original, corrected: value, in: entries) {
                    showConflict(for: suggestion, in: entries)
                }
            } catch {
                problem = String(describing: error)
            }
        }
    }

    private func guidance(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private func showConflict(for suggestion: DictionaryEntry, in entries: [DictionaryEntry]) {
        reviewedSuggestion = suggestion
        conflict = CorrectionSuggestion.conflict(for: suggestion, in: entries)
        destinationProblem = CorrectionSuggestion.destinationConflict(for: suggestion, in: entries).map {
            "“\(suggestion.term)” already belongs to the Dictionary rule “\($0.term)”. Edit that rule in Dictionary first."
        }
        replacement = CorrectionSuggestion.updates(for: suggestion, in: entries)?.saves.first?.written
        if replacement == nil, destinationProblem == nil {
            destinationProblem =
                "Reecho can’t replace this spelling without changing another rule. Edit the spelling directly in Dictionary."
        }
    }

    private func save() {
        problem = nil
        do {
            let entries = try dictionary.store.allEntries()
            guard let suggestion = CorrectionSuggestion.entry(original: original, corrected: corrected, in: entries)
            else { return }
            if CorrectionSuggestion.destinationConflict(for: suggestion, in: entries) != nil {
                showConflict(for: suggestion, in: entries)
                return
            }
            let currentConflict = CorrectionSuggestion.conflict(for: suggestion, in: entries)
            let updates = CorrectionSuggestion.updates(for: suggestion, in: entries)
            guard currentConflict == conflict,
                reviewedSuggestion?.aliases == suggestion.aliases,
                reviewedSuggestion?.term == suggestion.term,
                updates?.saves.first?.written == replacement
            else {
                showConflict(for: suggestion, in: entries)
                return
            }
            guard let updates else { return }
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

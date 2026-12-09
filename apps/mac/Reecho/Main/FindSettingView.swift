// FindSettingView.swift
// A native, keyboard-accessible search sheet for settings.

import ReechoCore
import SwiftUI

struct FindSettingView: View {
    let open: (SettingsSearch.Result) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var searchFocused: Bool
    @State private var query = ""

    var body: some View {
        let results = SettingsSearch.matches(
            query, includeExperimentalCleanup: DictationPipelinePreferences.exposesCleanup)
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("Find a Setting").font(.headline)
            TextField("Search settings", text: $query)
                .focused($searchFocused)
                .onSubmit {
                    if let first = results.first { choose(first) }
                }
            if results.isEmpty {
                Text(
                    query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? "Try “microphone”, “shortcut” or “volume”." : "No matching settings. Try a different word."
                )
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        ForEach(results) { result in
                            Button {
                                choose(result)
                            } label: {
                                HStack {
                                    Label(result.title, systemImage: result.page.symbolName)
                                    Spacer()
                                    Text(result.page.title).foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(Spacing.lg)
        .frame(width: 440, height: 280)
        .defaultFocus($searchFocused, true)
    }

    private func choose(_ result: SettingsSearch.Result) {
        open(result)
        dismiss()
    }
}

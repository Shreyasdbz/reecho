// Edits app-specific formatting rules from General settings.

import AppKit
import ReechoCore
import SwiftUI
import UniformTypeIdentifiers

struct AppFormattingSheet: View {
    let formatting: AppFormatting
    let isFormatTextEnabled: Bool
    let showFormatText: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft: AppFormattingRule?
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("App Formatting").font(.headline)
            Text(
                "Set how Reecho formats dictation in specific apps. Reecho uses the app and field type, not the text in the field."
            )
            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 4) {
                Text(
                    isFormatTextEnabled
                        ? "App rules only apply when Format Text is on."
                        : "Format Text is off. App rules won’t apply until you turn it on."
                )
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if draft == nil {
                    Button("Show Format Text in Dictation Pipeline", action: showFormatText)
                }
            }
            if let draft = Binding($draft) {
                editor(draft)
            } else {
                list
            }
            if let problem { Text(problem).foregroundStyle(.secondary) }
        }
        .padding(20)
        .frame(width: 490)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 12) {
            if formatting.rules.isEmpty {
                Text("No app rules").foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 100)
            } else {
                List(formatting.rules) { rule in
                    HStack {
                        Button {
                            problem = nil
                            draft = rule
                        } label: {
                            VStack(alignment: .leading) {
                                Text(rule.appName)
                                Text("\(rule.field.title) · \(rule.style.title)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.borderless)
                        Spacer()
                        Button("Remove \(rule.appName) rule for \(rule.field.title)", systemImage: "minus.circle") {
                            formatting.remove(rule.id)
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    }
                }
                .frame(height: 170)
            }
            HStack {
                Button("Add App…", systemImage: "plus", action: chooseApp)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
    }

    private func editor(_ rule: Binding<AppFormattingRule>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(rule.wrappedValue.appName).font(.headline)
            Picker("Apply In", selection: rule.field) {
                ForEach(AppFormattingRule.Field.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Picker("Formatting", selection: rule.style) {
                ForEach(AppFormattingRule.Style.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            VStack(alignment: .leading, spacing: 3) {
                LabeledContent("Recognized Text", value: AppFormattingRule.Style.exampleInput)
                LabeledContent("With This Rule", value: rule.wrappedValue.style.exampleOutput)
            }
            .font(.callout)
            Text(
                "A field-specific rule overrides Any Field. If Reecho can’t identify the field type, it uses Any Field."
            )
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") {
                    draft = nil
                    problem = nil
                }
                .keyboardShortcut(.cancelAction)
                Button("Save") {
                    if formatting.save(rule.wrappedValue) {
                        draft = nil
                        problem = nil
                    } else {
                        problem = "This app already has a rule for that field type."
                    }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.prompt = "Choose"
        panel.begin { result in
            guard result == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
            draft = AppFormattingRule(
                bundleIdentifier: id, appName: FileManager.default.displayName(atPath: url.path))
        }
    }
}

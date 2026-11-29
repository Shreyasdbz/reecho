// Search and open a main window destination without leaving the keyboard.

import ReechoCore
import SwiftUI

struct MainCommandBar: View {
    let current: MainPage
    let open: (MainPage) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searching: Bool
    @State private var query = ""
    @State private var highlighted: MainPage?

    private var results: [MainPage] { MainPage.destinations(matching: query) }
    private var active: MainPage? { highlighted ?? results.first }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Spacing.md) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Jump to a page", text: $query)
                    .font(.title3)
                    .textFieldStyle(.plain)
                    .focused($searching)
                    .onKeyPress(.upArrow) { move(by: -1) }
                    .onKeyPress(.downArrow) { move(by: 1) }
                    .onSubmit { if let active { choose(active) } }
                Button("Close", systemImage: "xmark.circle.fill") { dismiss() }
                    .labelStyle(.iconOnly).buttonStyle(.borderless).keyboardShortcut(.cancelAction)
                    .help("Close command bar")
            }
            .padding(Spacing.lg)
            .background(.thinMaterial)
            Divider()
            if results.isEmpty {
                Text("No matching pages")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(spacing: Spacing.xxs) {
                            ForEach(results) { page in
                                Button {
                                    choose(page)
                                } label: {
                                    HStack(spacing: Spacing.md) {
                                        Image(systemName: page.symbolName)
                                            .foregroundStyle(Color.accentColor).frame(width: 20)
                                        Text(page.title)
                                        Spacer()
                                        if page == current {
                                            Text("Current page").font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    .padding(Spacing.sm)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(
                                        page == active ? Color.accentColor.opacity(0.12) : .clear,
                                        in: RoundedRectangle(cornerRadius: 7)
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(page == active ? .isSelected : [])
                                .id(page)
                            }
                        }
                        .padding(Spacing.sm)
                    }
                    .onChange(of: active) { _, page in
                        if let page { scroll.scrollTo(page) }
                    }
                }
            }
            Divider()
            Text("↑ ↓  Select     ↵  Open     Esc  Close")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(Spacing.md)
                .accessibilityLabel("Use the arrow keys to select, Return to open or Escape to close")
        }
        .frame(width: 400, height: 350)
        .onChange(of: query) { highlighted = nil }
        .onAppear { searching = true }
    }

    private func move(by offset: Int) -> KeyPress.Result {
        guard let active, let index = results.firstIndex(of: active) else { return .ignored }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
            highlighted = results[min(max(index + offset, 0), results.count - 1)]
        }
        return .handled
    }

    private func choose(_ page: MainPage) {
        open(page)
        dismiss()
    }
}

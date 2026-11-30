// Search and open a main window destination without leaving the keyboard.

import ReechoCore
import SwiftUI

struct MainCommandBar: View {
    enum Destination: Hashable {
        case page(MainPage)
        case capture(StudioCaptureAction)
        case pin(UUID, pinned: Bool)

        var title: String {
            switch self {
            case .page(let page): page.title
            case .capture(let action): action.commandTitle
            case .pin(_, let pinned): pinned ? "Unpin Recording" : "Pin Recording"
            }
        }

        var symbol: String {
            switch self {
            case .page(let page): page.symbolName
            case .capture(let action): action.symbol
            case .pin(_, let pinned): pinned ? "pin.slash" : "pin"
            }
        }
    }

    let current: MainPage
    let canCapture: Bool
    let pinTarget: MemoEntry?
    let hotkeys: HotkeyConfiguration
    let commandKeyLabels: [UInt16: String]
    let open: (Destination) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searching: Bool
    @State private var query = ""
    @State private var highlighted: Destination?

    private var results: [Destination] {
        let pages = MainPage.destinations(matching: query).map { Destination.page($0) }
        let actions = canCapture ? StudioCaptureAction.matching(query).map { Destination.capture($0) } : []
        guard let pinTarget else { return pages + actions }
        let pin = Destination.pin(pinTarget.id, pinned: pinTarget.memo.isPinned)
        let matches = query.split(whereSeparator: \.isWhitespace).allSatisfy {
            pin.title.localizedCaseInsensitiveContains(String($0))
        }
        return pages + actions + (matches ? [pin] : [])
    }
    private var active: Destination? {
        if let highlighted, results.contains(highlighted) { return highlighted }
        return results.first
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Spacing.md) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Jump to a page or action", text: $query)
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
                Text("No matching pages or actions")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(spacing: Spacing.xxs) {
                            ForEach(results, id: \.self) { page in
                                Button {
                                    choose(page)
                                } label: {
                                    HStack(spacing: Spacing.md) {
                                        Image(systemName: page.symbol)
                                            .foregroundStyle(Color.accentColor).frame(width: 20)
                                        Text(page.title)
                                        Spacer()
                                        if page == .page(current) {
                                            Text("Current page").font(.caption).foregroundStyle(.secondary)
                                        } else if case .capture(let action) = page,
                                            action.shortcutAvailable(with: hotkeys, commandKeyLabels: commandKeyLabels)
                                        {
                                            Text(action.shortcutLabel).font(.caption).foregroundStyle(.secondary)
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

    private func choose(_ page: Destination) {
        open(page)
        dismiss()
    }
}

// SettingsForm.swift
// Grouped system forms and one-shot scroll requests from Find a Setting.

import ReechoCore
import SwiftUI

@Observable @MainActor
final class SettingsSearchNavigation {
    var pending: SettingsSearch.Result?
}

/// A page of settings: the system's grouped form.
struct SettingsForm<Content: View>: View {
    var page: MainPage? = nil
    @ViewBuilder let content: Content
    @Environment(SettingsSearchNavigation.self) private var search

    var body: some View {
        if let page {
            let anchor = search.pending.flatMap { $0.page == page ? $0.id : nil }
            ScrollViewReader { scroll in
                form.task(id: anchor) {
                    guard let anchor else { return }
                    scroll.scrollTo(anchor, anchor: .center)
                    search.pending = nil
                }
            }
        } else {
            form
        }
    }

    private var form: some View {
        Form { content }.formStyle(.grouped)
    }
}

extension View {
    func settingAnchor(_ anchor: SettingsSearch.Anchor) -> some View {
        id(anchor)
    }
}

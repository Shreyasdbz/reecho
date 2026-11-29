// SettingsForm.swift
// Grouped system forms and one-shot scroll requests from Find a Setting.

import ReechoCore
import SwiftUI

@Observable @MainActor
final class SettingsSearchNavigation {
    var pending: SettingsSearch.Result?
    var expandedDisclosures: Set<SettingsSearch.Anchor> = []

    func reveal(_ result: SettingsSearch.Result) {
        expandedDisclosures.formUnion(result.id.containingDisclosures)
        pending = result
    }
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

struct SettingsDisclosure<Content: View>: View {
    let title: String
    let anchor: SettingsSearch.Anchor
    @ViewBuilder let content: Content
    @Environment(SettingsSearchNavigation.self) private var search

    var body: some View {
        DisclosureGroup(
            title,
            isExpanded: Binding(
                get: { search.expandedDisclosures.contains(anchor) },
                set: { expanded in
                    if expanded {
                        search.expandedDisclosures.insert(anchor)
                    } else {
                        search.expandedDisclosures.remove(anchor)
                    }
                })
        ) {
            content
        }
        .settingAnchor(anchor)
    }
}

extension View {
    func settingAnchor(_ anchor: SettingsSearch.Anchor) -> some View {
        id(anchor)
    }
}

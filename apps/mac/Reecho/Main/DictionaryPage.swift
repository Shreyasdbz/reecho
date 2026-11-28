// DictionaryPage.swift
// SLOT FOR ISSUE #24. The personal dictionary (store, pipeline stage and its
// own page view) is built separately. Until it lands this page shows an
// empty state. To drop it in: replace the `EmptyState` below with the
// dictionary view; keep `PageScaffold(page: .dictionary)` around it so the
// title, margins and scrolling match the other pages. Nothing else in the
// window needs to change.

import ReechoCore
import SwiftUI

struct DictionaryPage: View {
    var body: some View {
        PageScaffold(page: .dictionary, scrolls: false) {
            // BEGIN DICTIONARY SLOT (issue #24)
            EmptyState(
                symbol: MainPage.dictionary.symbolName, title: "No words yet",
                detail: "Your own names, products and terms will be listed here, so Reecho spells them the way "
                    + "you do. The dictionary is not part of this version yet."
            )
            .accessibilityIdentifier("dictionary-slot")
            // END DICTIONARY SLOT
        }
    }
}

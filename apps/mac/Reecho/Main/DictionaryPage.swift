// DictionaryPage.swift
// SLOT FOR ISSUE #24. The personal dictionary (store, pipeline stage and its
// own page view) is built separately. Until it lands this page shows an
// empty state. To drop it in: replace the `ContentUnavailableView` between
// the markers with the dictionary view. Nothing else in the window changes;
// the split view supplies the title and toolbar.

import ReechoCore
import SwiftUI

struct DictionaryPage: View {
    var body: some View {
        // BEGIN DICTIONARY SLOT (issue #24)
        ContentUnavailableView(
            "No Words", systemImage: MainPage.dictionary.symbolName,
            description: Text("The dictionary isn’t available in this version.")
        )
        .accessibilityIdentifier("dictionary-slot")
        // END DICTIONARY SLOT
    }
}

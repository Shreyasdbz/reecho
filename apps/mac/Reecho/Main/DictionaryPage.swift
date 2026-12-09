// DictionaryPage.swift
// The Dictionary page of the main window. The page itself is
// `Dictionary/DictionaryView.swift`; the split view supplies the title and
// toolbar.

import SwiftUI

struct DictionaryPage: View {
    let dictionary: DictionaryWiring
    let snippetSync: SpokenSnippetSync

    var body: some View {
        DictionaryView(dictionary: dictionary, snippetSync: snippetSync)
    }
}

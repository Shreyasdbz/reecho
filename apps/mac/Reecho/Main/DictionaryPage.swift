// DictionaryPage.swift
// The Dictionary page of the main window. The page itself is
// `Dictionary/DictionaryView.swift`; the split view supplies the title and
// toolbar.

import ReechoCore
import SwiftUI

struct DictionaryPage: View {
    let dictionary: DictionaryWiring
    let snippets: SpokenSnippetStore

    var body: some View {
        DictionaryView(dictionary: dictionary, snippets: snippets)
    }
}

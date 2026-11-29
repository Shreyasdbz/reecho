// SettingsSearchTests.swift
// The local settings index matches terms and returns the right panes.

import Testing

@testable import ReechoCore

@Suite struct SettingsSearchTests {
    @Test func matchesSettingLabelsBeforeAliases() {
        let matches = SettingsSearch.matches("DiCTÁtion")
        #expect(matches.first?.title == "Stream dictation text")
        #expect(matches.contains { $0.page == .models })
    }

    @Test func matchesSynonymsAndPartialWordsAcrossTheLabelAndPage() {
        #expect(SettingsSearch.matches("  keys HOTK  ").first?.title == ShortcutAction.dictation.title)
        #expect(SettingsSearch.matches("mic input").map(\.page) == [.general])
        #expect(SettingsSearch.matches("iCloud dict").map(\.page) == [.storage])
        #expect(SettingsSearch.matches("trackpad vib").first?.page == .sounds)
    }

    @Test func handlesBlankAndUnmatchedQueries() {
        for query in ["", "  \n ", "...", "not a setting"] {
            #expect(SettingsSearch.matches(query).isEmpty)
        }
    }
}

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

    @Test func resultsIdentifyTheirRowsAcrossPanes() {
        let destinations: [(String, MainPage, SettingsSearch.Anchor)] = [
            ("updates", .general, .softwareUpdates),
            ("restore defaults", .keys, .restoreShortcuts),
            ("model details", .models, .modelDetails),
            ("memo library", .storage, .memoLibrary),
            ("volume", .sounds, .volume),
            ("manage history", .privacy, .manageHistory),
        ]
        for (query, page, anchor) in destinations {
            let result = SettingsSearch.matches(query).first
            #expect(result?.page == page)
            #expect(result?.id == anchor)
        }
    }

    @Test func matchesFullVisibleLabelsIncludingJoiningWordsAndPunctuation() {
        let labels: [(String, SettingsSearch.Anchor)] = [
            ("Check for updates", .checkForUpdates),
            ("Check Now", .checkNow),
            ("Check Now…", .checkNow),
            ("Install updates automatically", .installUpdatesAutomatically),
            ("Double-press to lock", .doublePress),
            ("Sync dictionary with this library", .syncDictionary),
            ("Manage History…", .manageHistory),
            ("Privacy Policy", .privacyPolicy),
        ]
        for (label, anchor) in labels {
            #expect(SettingsSearch.matches(label).first?.id == anchor)
        }
    }
}

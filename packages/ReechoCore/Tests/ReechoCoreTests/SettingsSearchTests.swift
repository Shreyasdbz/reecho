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

    @Test func distinguishesDictationAndStudioIndicators() {
        #expect(
            SettingsSearch.matches("recording indicator").map(\.title) == [
                "Show Studio recording indicator", "Dictation pill",
            ])
        #expect(SettingsSearch.matches("dictation pill").first?.id == .recordingIndicator)
        #expect(SettingsSearch.matches("studio recording indicator").first?.id == .studioRecordingIndicator)
    }

    @Test func resultsIdentifyTheirRowsAcrossPanes() {
        let destinations: [(String, MainPage, SettingsSearch.Anchor)] = [
            ("meeting overlay", .general, .meetingOverlay),
            ("dictation stages", .pipeline, .pipelineStages),
            ("format text", .pipeline, .pipelineFormatText),
            ("global formatting override", .pipeline, .pipelineFormatText),
            ("snippets", .pipeline, .pipelineExpandSnippets),
            ("dictation latency", .pipeline, .pipelineTimings),
            ("app formatting", .general, .appFormatting),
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

    @Test(arguments: DictationPipelineStep.allCases)
    func stageNamesLeadToTheirOwnPipelineRow(step: DictationPipelineStep) {
        let destination = SettingsSearch.pipelineStage(step)
        #expect(SettingsSearch.matches(step.title, includeExperimentalCleanup: true).first == destination)
        if step != .cleanup {
            #expect(SettingsSearch.matches(step.title).first == destination)
        }
        #expect(destination.page == .pipeline)
    }

    @Test func experimentalCleanupIsHiddenUnlessRequested() {
        #expect(!DictationPipelineStep.visibleSteps().contains(.cleanup))
        #expect(DictationPipelineStep.visibleSteps(includeExperimentalCleanup: true).contains(.cleanup))
        for query in ["Clean Up Text", "disfluency", "dictation"] {
            #expect(!SettingsSearch.matches(query).contains { $0.id == .pipelineCleanup })
        }
        #expect(SettingsSearch.matches("text disfluency").contains { $0.id == .pipelineFormatText })
        #expect(
            SettingsSearch.matches("text disfluency", includeExperimentalCleanup: true).first?.id == .pipelineCleanup)
    }

    @Test(arguments: ["start dictation", "dictation shortcuts"])
    func dictationControlQueriesPreferKeyAndMode(query: String) {
        let matches = SettingsSearch.matches(query).map(\.id)
        #expect(Array(matches.prefix(2)) == [.dictationKey, .dictationMode])
    }

    @Test func stageSearchCanUseItsPageNameAsContext() {
        #expect(SettingsSearch.matches("dictation audio").contains(SettingsSearch.pipelineStage(.resample)))
    }

    @Test func modelsDetailsSearchPrefersTheModelDetailsSection() {
        #expect(SettingsSearch.matches("models details").first?.id == .modelDetails)
    }

    @Test func existingNonPipelineResultsKeepTheirOrder() {
        let destinations: [(String, [SettingsSearch.Anchor])] = [
            (
                "models details",
                [.modelDetails, .showModelsInFinder, .modelName, .modelSize, .modelSource, .modelRevision]
            ),
            (
                "software update schedule",
                [.softwareUpdates, .checkForUpdates, .checkNow, .installUpdatesAutomatically]
            ),
            ("recording indicator", [.studioRecordingIndicator, .recordingIndicator]),
            (
                "dictation",
                [
                    .streamDictation, .recordingIndicator, .dictationKey, .dictationMode, .cancelDictation,
                    .compareProfiles, .neverStored,
                ]
            ),
        ]
        for (query, expected) in destinations {
            #expect(SettingsSearch.matches(query).filter { $0.page != .pipeline }.map(\.id) == expected)
        }
    }

    @Test func pipelineStagesHaveDistinctSearchAnchors() {
        let stages = DictationPipelineStep.allCases
        let anchors = Set(stages.map { SettingsSearch.pipelineStage($0).id })
        #expect(anchors.count == stages.count)
        #expect(!anchors.contains(.pipelineStages))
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

    @Test func fallsBackToTheMostMatchingWordsOnlyWhenThereIsNoFullMatch() {
        let updates = SettingsSearch.matches("software update schedule").map(\.id)
        #expect(Array(updates.prefix(3)) == [.softwareUpdates, .checkForUpdates, .checkNow])
        #expect(SettingsSearch.matches("preview vibration").first?.id == .previewHaptics)
        #expect(SettingsSearch.matches("download model").first?.id == .compareProfiles)
        #expect(SettingsSearch.matches("storage").first?.page == .storage)
        #expect(SettingsSearch.matches("check for updates").map(\.id) == [.checkForUpdates])
    }

    @Test func fallbackIgnoresJoiningWordsAndDoesNotCountRepeatedTermsTwice() {
        #expect(SettingsSearch.matches("for the nonexistent").isEmpty)
        #expect(
            SettingsSearch.matches("volume software update volume").map(\.id)
                == SettingsSearch.matches("volume software update").map(\.id)
        )
        #expect(SettingsSearch.matches("for unmatched volume").map(\.id) == [.volume])
    }

    @Test func modelDetailResultsTargetTheirOwnRows() {
        let destinations: [(String, SettingsSearch.Anchor)] = [
            ("model size", .modelSize),
            ("model source", .modelSource),
            ("model revision", .modelRevision),
            ("show models in finder", .showModelsInFinder),
        ]
        for (query, anchor) in destinations {
            let result = SettingsSearch.matches(query).first
            #expect(result?.page == .models)
            #expect(result?.id == anchor)
            #expect(result?.id.containingDisclosures == [.modelDetails])
        }
        #expect(SettingsSearch.Anchor.modelDetails.containingDisclosures.isEmpty)
    }
}

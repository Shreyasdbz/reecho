// SettingsSearch.swift
// The local index of named settings and the words people might use to find them.

import Foundation

/// Searches setting names and aliases and returns their existing settings pages.
public enum SettingsSearch {
    /// Stable identifiers shared by the index and the corresponding form rows.
    public enum Anchor: Sendable {
        case openAtLogin, recordingIndicator, studioRecordingIndicator, meetingOverlay, streamDictation,
            formattingLanguage, testMicrophone, softwareUpdates, automaticSummaries
        case checkForUpdates, installUpdatesAutomatically, checkNow, appFormatting
        case dictationKey, dictationMode, doublePress, pasteLast, cancelDictation, restoreShortcuts
        case activeProfile, compareProfiles, modelDetails
        case pipelineStages, pipelinePrepareAudio, pipelineTrimSilence, pipelineRecognizeSpeech,
            pipelineExpandSnippets, pipelineFormatText, pipelineCleanup, pipelineApplyDictionary, pipelineTimings
        case modelName, modelSize, modelSource, modelRevision, showModelsInFinder, summaryModel
        case memoLibrary, syncDictionary
        case playSounds, volume, previewSounds, hapticFeedback, previewHaptics
        case storedData, neverStored, network, manageHistory, privacyPolicy

        public var containingDisclosures: [Anchor] {
            switch self {
            case .modelName, .modelSize, .modelSource, .modelRevision, .showModelsInFinder: [.modelDetails]
            default: []
            }
        }
    }

    /// The displayed setting name and the pane that contains it.
    public struct Result: Identifiable, Equatable, Sendable {
        public let id: Anchor
        public let title: String
        public let page: MainPage
    }

    /// Prefers full matches, ranking Pipeline stages that need the page name after other full matches.
    public static func matches(_ query: String, includeExperimentalCleanup: Bool = false) -> [Result] {
        let terms = words(query)
        guard !terms.isEmpty else { return [] }
        let meaningful = Set(terms).subtracting(joiningWords)
        let visibleEntries = entries.filter { includeExperimentalCleanup || $0.result.id != .pipelineCleanup }
        let scored = visibleEntries.enumerated().map { index, entry in
            let labels = words(entry.result.title)
            let ownWords = labels + words(entry.aliases)
            let allWords = ownWords + words(entry.result.page.title)
            let fullMatch = terms.allSatisfy { term in allWords.contains { $0.hasPrefix(term) } }
            let contextualStageMatch =
                fullMatch && pipelineStageAnchors.contains(entry.result.id)
                && !terms.allSatisfy { term in ownWords.contains { $0.hasPrefix(term) } }
            let fullLabelScore = terms.count { term in labels.contains { $0.hasPrefix(term) } }
            let partialScore = meaningful.count { term in allWords.contains { $0.hasPrefix(term) } }
            let partialLabelScore = meaningful.count { term in labels.contains { $0.hasPrefix(term) } }
            return (
                result: entry.result, index: index, fullMatch: fullMatch, contextualStageMatch: contextualStageMatch,
                fullLabelScore: fullLabelScore,
                partialScore: partialScore, partialLabelScore: partialLabelScore
            )
        }
        let full = scored.filter(\.fullMatch)
        if !full.isEmpty {
            return full.sorted {
                if $0.contextualStageMatch != $1.contextualStageMatch { return !$0.contextualStageMatch }
                return ($0.fullLabelScore, -$0.index) > ($1.fullLabelScore, -$1.index)
            }
            .map(\.result)
        }
        return scored.filter { $0.partialScore > 0 }
            .sorted {
                ($0.partialScore, $0.partialLabelScore, -$0.index) > ($1.partialScore, $1.partialLabelScore, -$1.index)
            }
            .map(\.result)
    }

    private static let joiningWords: Set<Substring> = [
        "a", "an", "and", "at", "for", "in", "of", "on", "or", "the", "this", "to", "with",
    ]

    private static func words(_ text: String) -> [Substring] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }
    }

    public static let dictationPillTitle = "Dictation pill"
    public static let studioRecordingIndicatorTitle = "Show Studio recording indicator"

    /// The global switch that can bypass app-specific formatting rules.
    public static let formatText = pipelineStage(.formatting)

    /// The search destination for a single stage, not the whole stages section.
    public static func pipelineStage(_ step: DictationPipelineStep) -> Result {
        let anchor: Anchor =
            switch step {
            case .resample: .pipelinePrepareAudio
            case .trim: .pipelineTrimSilence
            case .speech: .pipelineRecognizeSpeech
            case .snippets: .pipelineExpandSnippets
            case .formatting: .pipelineFormatText
            case .cleanup: .pipelineCleanup
            case .dictionary: .pipelineApplyDictionary
            }
        return Result(id: anchor, title: step.title, page: .pipeline)
    }

    private static let pipelineStageAnchors = Set(DictationPipelineStep.allCases.map { pipelineStage($0).id })

    private static let entries: [(result: Result, aliases: String)] = [
        (Result(id: .openAtLogin, title: "Open at login", page: .general), "launch startup start boot"),
        (
            Result(id: .studioRecordingIndicator, title: studioRecordingIndicatorTitle, page: .general),
            "live edge capsule studio meeting memo dots"
        ),
        (
            Result(id: .meetingOverlay, title: "Meeting overlay", page: .general),
            "floating pill studio drag shake position"
        ),
        (
            Result(id: .automaticSummaries, title: "Automatic summaries", page: .general),
            "summary studio memo meeting apple intelligence"
        ),
        (
            Result(id: .streamDictation, title: "Stream dictation text", page: .general),
            "live insertion typing interim partial"
        ),
        (
            Result(id: .recordingIndicator, title: dictationPillTitle, page: .general),
            "recording indicator waveform visibility hide show"
        ),
        (Result(id: .formattingLanguage, title: "Formatting language", page: .general), "locale punctuation numbers"),
        (Result(id: .appFormatting, title: "App Formatting", page: .general), "context app field per application"),
        (Result(id: .testMicrophone, title: "Test Microphone", page: .general), "mic audio input level"),
        (Result(id: .softwareUpdates, title: "Software Updates", page: .general), "version"),
        (Result(id: .checkForUpdates, title: "Check for updates", page: .general), "schedule manual frequency"),
        (
            Result(id: .installUpdatesAutomatically, title: "Install updates automatically", page: .general),
            "automatic updates"
        ),
        (Result(id: .checkNow, title: "Check Now…", page: .general), "software updates manual immediately"),
        (
            Result(id: .dictationKey, title: ShortcutAction.dictation.title, page: .keys),
            "start shortcuts hotkey keyboard fn control option"
        ),
        (
            Result(id: .dictationMode, title: "Dictation mode", page: .keys),
            "start shortcuts push to talk toggle hold press"
        ),
        (Result(id: .doublePress, title: "Double-press to lock", page: .keys), "hands free double tap"),
        (Result(id: .pasteLast, title: ShortcutAction.pasteLast.title, page: .keys), "shortcut clipboard hotkey"),
        (Result(id: .cancelDictation, title: "Cancel dictation", page: .keys), "escape esc shortcut"),
        (Result(id: .restoreShortcuts, title: "Restore Defaults", page: .keys), "reset shortcuts hotkeys keybindings"),
        (Result(id: .activeProfile, title: "Active profile", page: .models), "current speech model"),
        (Result(id: .pipelineStages, title: "Dictation Stages", page: .pipeline), ""),
        (pipelineStage(.resample), "resampling sample rate audio preparation"),
        (pipelineStage(.trim), "remove quiet start end"),
        (pipelineStage(.speech), "speech recognition transcribe"),
        (pipelineStage(.snippets), "text expansion spoken shortcuts"),
        (formatText, "app formatting rules global override punctuation numbers"),
        (pipelineStage(.cleanup), "local AI repeated words disfluency"),
        (pipelineStage(.dictionary), "personal vocabulary spelling"),
        (Result(id: .pipelineTimings, title: "Latest dictation timings", page: .pipeline), "latency duration"),
        (
            Result(id: .compareProfiles, title: "Compare profiles", page: .models),
            "switch balanced accurate dictation download model"
        ),
        (Result(id: .modelDetails, title: "Model details", page: .models), "information"),
        (Result(id: .modelName, title: "Model", page: .models), "name model details"),
        (Result(id: .modelSize, title: "Model size", page: .models), "disk space model details"),
        (Result(id: .modelSource, title: "Source", page: .models), "repository model details"),
        (Result(id: .summaryModel, title: "Studio Summaries", page: .models), "download local summary model qwen"),
        (Result(id: .modelRevision, title: "Revision", page: .models), "version model details"),
        (Result(id: .showModelsInFinder, title: "Show Models in Finder", page: .models), "folder files model details"),
        (
            Result(id: .memoLibrary, title: "Memo library", page: .storage),
            "studio location on my mac choose folder icloud drive files show library in finder"
        ),
        (
            Result(id: .syncDictionary, title: "Sync dictionary with this library", page: .storage),
            "shared words icloud"
        ),
        (Result(id: .playSounds, title: "Play sounds", page: .sounds), "chime cue mute"),
        (Result(id: .volume, title: "Volume", page: .sounds), "loudness quiet sound"),
        (Result(id: .previewSounds, title: "Preview Sounds", page: .sounds), "start stop error cancel cues"),
        (
            Result(id: .hapticFeedback, title: "Haptic feedback", page: .sounds),
            "vibration trackpad force touch"
        ),
        (
            Result(id: .previewHaptics, title: "Preview Haptics", page: .sounds),
            "vibration trackpad start inserted error"
        ),
        (Result(id: .storedData, title: "Stored Data", page: .privacy), "local recordings transcripts retention"),
        (Result(id: .neverStored, title: "Never Stored", page: .privacy), "dictation audio usage data"),
        (Result(id: .network, title: "Network", page: .privacy), "offline internet connections"),
        (Result(id: .manageHistory, title: "Manage History…", page: .privacy), "delete transcripts retention"),
        (Result(id: .privacyPolicy, title: "Privacy Policy", page: .privacy), ""),
    ]
}

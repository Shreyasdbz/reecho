// MainWindow.swift
// The pages of the main window, in sidebar order, with their names and symbols,
// and the rule for when the app shows in the Dock.
// The views are in apps/mac/Reecho/Main.

import Foundation

/// A capture action in the Studio launchpad and main-window command bar.
public enum StudioCaptureAction: String, Sendable, CaseIterable, Identifiable {
    case memo, meeting, screen

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .memo: "Memo"
        case .meeting: "Meeting"
        case .screen: "New Screen Recording"
        }
    }
    public var commandTitle: String {
        self == .screen ? "\(title)…" : "Record \(title)" + (self == .meeting ? "…" : "")
    }
    public var symbol: String {
        switch self {
        case .memo: "mic"
        case .meeting: "person.2"
        case .screen: "rectangle.dashed.badge.record"
        }
    }
    public var startTitle: String {
        self == .screen ? commandTitle : "Start \(title)" + (self == .meeting ? "…" : "")
    }
    public var shortcutLabel: String { self == .screen ? "" : self == .memo ? "⇧⌘N" : "⌥⌘N" }

    /// A user-configured global shortcut takes precedence over the in-window command.
    public func shortcutAvailable(with configuration: HotkeyConfiguration, commandKeyLabels: [UInt16: String]) -> Bool {
        guard self != .screen else { return false }
        let modifiers: HotkeyModifiers = self == .memo ? [.shift, .command] : [.option, .command]
        return configuration.allowsWindowShortcut(
            "n", modifiers: modifiers, defaultKeyCode: 45, commandKeyLabels: commandKeyLabels)
    }

    /// Search each capture action by its name, kind, or Studio.
    public static func matching(_ query: String) -> [Self] {
        let words = query.split(whereSeparator: \.isWhitespace)
        return allCases.filter { action in
            let searchText = "Studio Start Record \(action.commandTitle)"
            return words.allSatisfy { searchText.localizedStandardContains($0) }
        }
    }
}

/// The optional in-window shortcut for reading a Studio transcript.
public enum StudioReadAloudShortcut {
    /// Return an empty AppKit key equivalent when a global binding takes precedence.
    public static func keyEquivalent(with configuration: HotkeyConfiguration, commandKeyLabels: [UInt16: String])
        -> String
    {
        configuration.allowsWindowShortcut(
            "r", modifiers: [.option, .command], defaultKeyCode: 15, commandKeyLabels: commandKeyLabels)
            ? "r" : ""
    }
}

extension HotkeyConfiguration {
    fileprivate func allowsWindowShortcut(
        _ key: String, modifiers: HotkeyModifiers, defaultKeyCode: UInt16, commandKeyLabels: [UInt16: String]
    ) -> Bool {
        func conflicts(_ trigger: HotkeyTrigger) -> Bool {
            switch trigger {
            case .modifiers(let required):
                return modifiers.isSuperset(of: required.standardModifiers)
            case .key(let code, let required):
                let label = commandKeyLabels.isEmpty && code == defaultKeyCode ? key : commandKeyLabels[code]
                return required == modifiers && label?.lowercased() == key
            }
        }
        return pasteLast.map(conflicts) != true && !triggers.contains(where: conflicts)
    }
}

/// A page of the main window.
public enum MainPage: String, Sendable, CaseIterable, Identifiable {
    case studio, history, dictionary
    case general, keys, models, pipeline, storage, sounds, privacy
    case guide, about

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .guide: "Quick Guide"
        case .studio: "Studio"
        case .general: "General"
        case .keys: "Keys"
        case .dictionary: "Dictionary"
        case .history: "History"
        case .sounds: "Sounds & Feedback"
        case .models: "Models"
        case .pipeline: "Dictation Pipeline"
        case .storage: "Storage"
        case .privacy: "Privacy"
        case .about: "About"
        }
    }

    /// The SF Symbol in the sidebar.
    public var symbolName: String {
        switch self {
        case .guide: "book"
        case .studio: "waveform"
        case .general: "gearshape"
        case .keys: "keyboard"
        case .dictionary: "character.book.closed"
        case .history: "clock"
        case .sounds: "speaker.wave.2"
        case .models: "cpu"
        case .pipeline: "list.bullet.indent"
        case .storage: "folder"
        case .privacy: "lock"
        case .about: "info.circle"
        }
    }

    /// A sidebar section groups saved content, preferences, or help. The route IDs stay stable across releases.
    public enum SidebarSection: String, CaseIterable, Sendable {
        case library = "Library"
        case settings = "Settings"
        case help = "Help"

        public var pages: [MainPage] {
            switch self {
            case .library: [.studio, .history, .dictionary]
            case .settings: [.general, .keys, .models, .pipeline, .storage, .sounds, .privacy]
            case .help: [.guide, .about]
            }
        }
    }

    /// Pages in display order, grouped by purpose.
    public static var groups: [[MainPage]] { SidebarSection.allCases.map(\.pages) }

    /// Reads a page name for the debug hook; anything else is General.
    public init(name: String?) {
        self = name.flatMap(MainPage.init(rawValue:)) ?? .general
    }

    /// Restores the last destination, or opens Studio for a new installation.
    public static func restored(from name: String?) -> MainPage {
        name.flatMap(MainPage.init(rawValue:)) ?? .studio
    }

    /// Finds pages in sidebar order by title, section or alias, regardless of case and accents.
    public static func destinations(matching query: String) -> [MainPage] {
        let terms = query.split(whereSeparator: \.isWhitespace)
        return SidebarSection.allCases.flatMap { section in
            section.pages.filter { page in
                let aliases = page == .dictionary ? " spoken snippets text expansion email signature" : ""
                let label = "\(page.title) \(section.rawValue)\(aliases)"
                return terms.allSatisfy {
                    label.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]) != nil
                }
            }
        }
    }
}

/// Whether Reecho shows in the Dock and the app switcher.
public enum DockPresence {
    /// Reecho is a menu bar app and stays out of the Dock, except while one of its ordinary
    /// windows is open: a window without a Dock icon cannot be reached with Command-Tab and is
    /// easily lost behind other apps.
    public static func showsInDock(mainWindowOpen: Bool, onboardingOpen: Bool) -> Bool {
        mainWindowOpen || onboardingOpen
    }
}

/// What the app stores and what leaves the Mac, as shown on the Privacy page. docs/PRIVACY.md says
/// the same in full; change both together.
public struct PrivacyFact: Sendable, Equatable, Identifiable {
    public let title: String
    public let detail: String
    public var id: String { title }

    public static let stored: [PrivacyFact] = [
        PrivacyFact(
            title: "Studio recordings",
            detail:
                "Audio, transcripts, notes and any speaker timings stay in your library until you delete the recording."
        ),
        PrivacyFact(title: "Transcripts", detail: "Text, time and destination app. Kept as set in History."),
        PrivacyFact(title: "Settings", detail: "Saved in the app’s preferences."),
        PrivacyFact(title: "Speech model", detail: "Downloaded once and verified each time it loads."),
    ]

    public static let neverStored: [PrivacyFact] = [
        PrivacyFact(title: "Dictation audio", detail: "Transcribed in memory, then discarded."),
        PrivacyFact(title: "Usage data", detail: "No account, analytics, system profile or crash reports."),
    ]

    public static let clipboard = PrivacyFact(
        title: "Clipboard",
        detail: "If pasting fails, Reecho may leave the dictation on the clipboard so you can paste it yourself.")

    public static let network: [PrivacyFact] = [
        PrivacyFact(
            title: "Assistant access",
            detail: "An assistant you authorize can read shared meeting transcripts. Its provider may receive the text."
        ),
        PrivacyFact(
            title: "Library sync",
            detail: "iCloud Drive syncs the memos in your chosen library. Sharing its dictionary is a separate choice."),
        PrivacyFact(
            title: "Model download",
            detail: "Speech files and the optional summary model come from huggingface.co. No transcript data is sent."),
        PrivacyFact(
            title: "Software updates",
            detail: "Check Now and optional scheduled checks connect to the Reecho website. No system profile is sent."),
    ]
}

/// The project's pages on the web, linked from Privacy and About. Opening one is the user's
/// browser's request, not the app's.
public enum ProjectLinks {
    public static let repository = "https://github.com/Shreyasdbz/reecho"
    public static let issues = "\(repository)/issues"
    public static let newIssue = "\(repository)/issues/new"
    public static let privacyPolicy = "\(repository)/blob/main/docs/PRIVACY.md"
    public static let licence = "\(repository)/blob/main/LICENSE"
    public static let licenceName = "Apache License 2.0"
}

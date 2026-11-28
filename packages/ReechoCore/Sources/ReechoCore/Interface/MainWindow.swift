// MainWindow.swift
// The pages of the main window, in sidebar order, with their names, symbols
// and one-line descriptions, and the rule for when the app shows in the Dock.
// The views are in apps/mac/Reecho/Main.

/// A page of the main window.
public enum MainPage: String, Sendable, CaseIterable, Identifiable {
    case general
    case keys
    case dictionary
    case history
    case sounds
    case models
    case privacy
    case about

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .general: "General"
        case .keys: "Keys"
        case .dictionary: "Dictionary"
        case .history: "History"
        case .sounds: "Sounds & Feedback"
        case .models: "Models"
        case .privacy: "Privacy"
        case .about: "About"
        }
    }

    /// One line under the page title.
    public var subtitle: String {
        switch self {
        case .general: "How Reecho starts, looks and which language it formats for."
        case .keys: "The keys that start a dictation and paste the last one again."
        case .dictionary: "Names and terms Reecho should spell your way."
        case .history: "What you dictated, kept on this Mac only."
        case .sounds: "The cues you hear and feel when a dictation starts and ends."
        case .models: "The speech model that runs on this Mac."
        case .privacy: "What Reecho stores, and the one thing it downloads."
        case .about: "Version, licence and the work Reecho builds on."
        }
    }

    /// The SF Symbol in the sidebar.
    public var symbolName: String {
        switch self {
        case .general: "gearshape"
        case .keys: "keyboard"
        case .dictionary: "character.book.closed"
        case .history: "clock"
        case .sounds: "speaker.wave.2"
        case .models: "cpu"
        case .privacy: "lock"
        case .about: "info.circle"
        }
    }

    /// The sidebar groups: what you use, then how it behaves, then what it is.
    public static let groups: [[MainPage]] = [
        [.general, .keys, .dictionary, .history], [.sounds, .models], [.privacy, .about],
    ]

    /// Reads a page name (debug hook, restored selection); anything else is General.
    public init(name: String?) {
        self = name.flatMap(MainPage.init(rawValue:)) ?? .general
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
            title: "Transcripts",
            detail: "The text of each dictation, with its time, whether it was inserted and the app it went to, "
                + "in a database in ~/Library/Application Support/Reecho/History. Kept for as long as the History "
                + "setting says; deleting removes the text from the file."),
        PrivacyFact(
            title: "Settings",
            detail: "Your choices on these pages and how far setup got, in the app's preferences."),
        PrivacyFact(
            title: "The speech model",
            detail: "Downloaded once to ~/Library/Application Support/Reecho/Models and checked against a known "
                + "checksum every time it is loaded."),
    ]

    public static let neverStored: [PrivacyFact] = [
        PrivacyFact(
            title: "Audio",
            detail: "Your voice is held in memory while it is transcribed and then discarded. It is never "
                + "written to disk."),
        PrivacyFact(
            title: "Usage data",
            detail: "There is no account, no analytics, no crash reporting and no update check."),
    ]

    public static let network: [PrivacyFact] = [
        PrivacyFact(
            title: "Model download",
            detail: "The only network request Reecho makes: fetching the speech model files from "
                + "huggingface.co during setup, or again if a file is missing or damaged. Nothing about you or "
                + "your dictations is sent."),
        PrivacyFact(
            title: "Links you click",
            detail: "The links on the Privacy and About pages open in your browser."),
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

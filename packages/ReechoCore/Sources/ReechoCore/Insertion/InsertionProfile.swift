// InsertionProfile.swift
// The per-app table: which strategies to try for an app and in what order.
// The entries come from the insertion matrix (testing/insertion-matrix).

/// How to insert into one app.
public struct InsertionProfile: Sendable, Equatable {
    /// Strategies in the order they are tried.
    public var strategies: [InsertionStrategyKind]
    /// Whether the Return key adds a line break in this app's text fields. Where it may instead send a
    /// message, submit a form or run a command, text with line breaks is never typed as key events.
    public var returnInsertsLineBreak: Bool
    /// Whether this app's editor preserves a single Undo across successive Accessibility edits.
    public var streamsAccessibility: Bool

    public init(
        strategies: [InsertionStrategyKind], returnInsertsLineBreak: Bool = false, streamsAccessibility: Bool = false
    ) {
        self.strategies = strategies
        self.returnInsertsLineBreak = returnInsertsLineBreak
        self.streamsAccessibility = streamsAccessibility
    }

    /// For apps without an entry: Accessibility first because it touches neither the pasteboard nor
    /// the keyboard, and it is only trusted when the target's text confirms it.
    public static let standard = InsertionProfile(strategies: [.accessibility, .pasteboard, .keyEvents])

    /// For apps whose Accessibility insert is known not to work: skip the attempt and its verification wait.
    public static let pasteFirst = InsertionProfile(strategies: [.pasteboard, .keyEvents])
}

/// The table of profiles by bundle identifier.
public struct InsertionProfiles: Sendable, Equatable {
    public var fallback: InsertionProfile
    public var byBundleIdentifier: [String: InsertionProfile]

    public init(fallback: InsertionProfile = .standard, byBundleIdentifier: [String: InsertionProfile] = [:]) {
        self.fallback = fallback
        self.byBundleIdentifier = byBundleIdentifier
    }

    /// The profile for an app; the fallback when the app is unknown or has no entry.
    public func profile(for bundleIdentifier: String?) -> InsertionProfile {
        guard let bundleIdentifier else { return fallback }
        return byBundleIdentifier[bundleIdentifier] ?? fallback
    }

    /// The order in which strategies are considered for `text` in an app.
    /// - Parameter forcing: Restricts the chain to one strategy (used by the insertion matrix).
    public func plan(
        for bundleIdentifier: String?,
        text: String,
        forcing: InsertionStrategyKind? = nil
    ) -> [PlannedStrategy] {
        let profile = profile(for: bundleIdentifier)
        let hasLineBreak = text.contains(where: \.isNewline)
        return (forcing.map { [$0] } ?? profile.strategies).map { kind in
            if kind == .keyEvents, hasLineBreak, !profile.returnInsertsLineBreak {
                return PlannedStrategy(
                    kind: kind,
                    exclusion: "the text has line breaks and Return may submit or run it in this app"
                )
            }
            return PlannedStrategy(kind: kind, exclusion: nil)
        }
    }
}

/// A strategy in an app's plan, with the rule that excludes it for this text, if any.
public struct PlannedStrategy: Sendable, Equatable {
    public let kind: InsertionStrategyKind
    public let exclusion: String?
}

extension InsertionProfiles {
    /// The table measured in testing/insertion-matrix.
    public static let measured = InsertionProfiles(byBundleIdentifier: [
        "com.apple.TextEdit": InsertionProfile(
            strategies: InsertionProfile.standard.strategies, returnInsertsLineBreak: true, streamsAccessibility: true),
        "com.apple.Notes": InsertionProfile(
            strategies: InsertionProfile.standard.strategies, returnInsertsLineBreak: true),
        "com.apple.Stickies": InsertionProfile(
            strategies: InsertionProfile.standard.strategies, streamsAccessibility: true),
        "com.apple.Terminal": .pasteFirst,
        "com.apple.Safari": .pasteFirst,
        "com.google.Chrome": .pasteFirst,
    ])
}

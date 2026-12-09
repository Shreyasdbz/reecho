// Resolves explicit formatting preferences using only an app identifier and a field kind.

import Foundation

/// A local formatting rule for one app, optionally limited to a field type.
public struct AppFormattingRule: Codable, Identifiable, Equatable, Sendable {
    public enum Field: String, CaseIterable, Codable, Sendable {
        case any, singleLine, multiline

        public var title: String {
            switch self {
            case .any: "Any Field"
            case .singleLine: "Single-Line Fields"
            case .multiline: "Multiline Fields"
            }
        }
    }

    public enum Style: String, CaseIterable, Codable, Sendable {
        case standard, noAddedPeriod, numbersAsSpoken

        public var title: String {
            switch self {
            case .standard: "Standard"
            case .noAddedPeriod: "Don’t Add a Final Period"
            case .numbersAsSpoken: "Keep Spoken Numbers"
            }
        }

        public var formatter: RuleFormatter {
            RuleFormatter(
                options: RuleFormatterOptions(
                    formatNumbers: self != .numbersAsSpoken, ensureFinalPunctuation: self != .noAddedPeriod))
        }

        /// An example of the English formatter’s effect on recognized text.
        public static let exampleInput = "i have twenty five apples"

        /// Runs the same formatter used for dictation on the shared example.
        public var exampleOutput: String { formatter.format(Self.exampleInput, language: "en") }
    }

    public let id: UUID
    public let bundleIdentifier: String
    public let appName: String
    public var field: Field
    public var style: Style

    public init(
        id: UUID = UUID(), bundleIdentifier: String, appName: String, field: Field = .any,
        style: Style = .noAddedPeriod
    ) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.field = field
        self.style = style
    }

    /// An exact field match wins over an app-wide rule; unknown fields only use app-wide rules.
    public static func style(
        for bundleIdentifier: String, field: Field?, rules: [Self]
    ) -> Style {
        let matching = rules.filter { $0.bundleIdentifier == bundleIdentifier }
        return matching.first { $0.field == field }?.style
            ?? matching.first { $0.field == .any }?.style
            ?? .standard
    }
}

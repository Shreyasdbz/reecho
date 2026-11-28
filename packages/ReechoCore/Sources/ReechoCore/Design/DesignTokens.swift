// DesignTokens.swift
// The design system as data: colours for light and dark (and Increase
// Contrast), the SF type scale, spacing, corner radii, elevation and motion.
// This is the single source of the values; the app target turns them into
// SwiftUI types (apps/mac/Reecho/Design/Theme.swift) and no view states a
// colour, size or duration of its own. Described in docs/design/design-system.md.

import Foundation

/// The appearance a colour is resolved for.
public struct ColorScheme: Sendable, Equatable, Hashable {
    public var isDark: Bool
    /// The system's Increase Contrast setting.
    public var increasedContrast: Bool

    public init(isDark: Bool, increasedContrast: Bool = false) {
        self.isDark = isDark
        self.increasedContrast = increasedContrast
    }

    /// Every combination, for tests and for the token table in the docs.
    public static let all: [ColorScheme] = [false, true].flatMap { dark in
        [false, true].map { ColorScheme(isDark: dark, increasedContrast: $0) }
    }
}

/// A colour in sRGB, components 0...1.
public struct RGBA: Sendable, Equatable, Hashable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// From 0xRRGGBB.
    public init(hex: UInt32, alpha: Double = 1) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255, alpha: alpha)
    }

    /// The same colour with another opacity.
    public func opacity(_ alpha: Double) -> RGBA {
        RGBA(red: red, green: green, blue: blue, alpha: alpha)
    }

    /// This colour drawn over an opaque `background`.
    public func over(_ background: RGBA) -> RGBA {
        RGBA(
            red: red * alpha + background.red * (1 - alpha), green: green * alpha + background.green * (1 - alpha),
            blue: blue * alpha + background.blue * (1 - alpha))
    }

    /// WCAG 2 relative luminance, ignoring alpha.
    public var luminance: Double {
        0.2126 * RGBA.linear(red) + 0.7152 * RGBA.linear(green) + 0.0722 * RGBA.linear(blue)
    }

    /// An sRGB component as linear light.
    static func linear(_ value: Double) -> Double {
        value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }

    /// WCAG 2 contrast ratio between this colour and `other` as drawn over `background`: 1...21.
    public func contrast(with other: RGBA, over background: RGBA? = nil) -> Double {
        let first = background.map { over($0) } ?? self
        let second = background.map { other.over($0) } ?? other
        let (light, dark) = (max(first.luminance, second.luminance), min(first.luminance, second.luminance))
        return (light + 0.05) / (dark + 0.05)
    }
}

/// A colour with a value for each appearance.
public struct ColorToken: Sendable, Equatable {
    public let light: RGBA
    public let dark: RGBA
    /// Values under Increase Contrast; `nil` keeps the normal ones.
    public let lightContrast: RGBA?
    public let darkContrast: RGBA?

    public init(light: RGBA, dark: RGBA, lightContrast: RGBA? = nil, darkContrast: RGBA? = nil) {
        self.light = light
        self.dark = dark
        self.lightContrast = lightContrast
        self.darkContrast = darkContrast
    }

    /// The same colour in every appearance.
    public init(_ fixed: RGBA) {
        self.init(light: fixed, dark: fixed)
    }

    public func resolved(_ scheme: ColorScheme) -> RGBA {
        switch (scheme.isDark, scheme.increasedContrast) {
        case (false, false): light
        case (true, false): dark
        case (false, true): lightContrast ?? light
        case (true, true): darkContrast ?? dark
        }
    }
}

/// The palette. Nearly everything is a neutral; the violet-maroon accent marks the one thing on
/// a surface that is selected, primary or live.
public enum Palette {
    // Backgrounds, from the window up.
    public static let window = ColorToken(light: RGBA(hex: 0xFAF9FA), dark: RGBA(hex: 0x151416))
    public static let sidebar = ColorToken(light: RGBA(hex: 0xF2F1F2), dark: RGBA(hex: 0x1B1A1D))
    /// Cards and grouped rows.
    public static let surface = ColorToken(light: RGBA(hex: 0xFFFFFF), dark: RGBA(hex: 0x212023))
    /// Hovered rows, key caps, wells inside a surface.
    public static let surfaceSunken = ColorToken(light: RGBA(hex: 0xF1F0F1), dark: RGBA(hex: 0x2A292D))
    public static let separator = ColorToken(
        light: RGBA(hex: 0x1A191B, alpha: 0.09), dark: RGBA(hex: 0xF3F2F4, alpha: 0.10),
        lightContrast: RGBA(hex: 0x1A191B, alpha: 0.42), darkContrast: RGBA(hex: 0xF3F2F4, alpha: 0.48))

    // Text.
    public static let textPrimary = ColorToken(
        light: RGBA(hex: 0x1A191B), dark: RGBA(hex: 0xF3F2F4),
        lightContrast: RGBA(hex: 0x000000), darkContrast: RGBA(hex: 0xFFFFFF))
    public static let textSecondary = ColorToken(
        light: RGBA(hex: 0x5E5C61), dark: RGBA(hex: 0xABA8AF),
        lightContrast: RGBA(hex: 0x3A383C), darkContrast: RGBA(hex: 0xD6D4D9))
    /// Placeholders and footnotes; not for text that must be read to use the app.
    public static let textTertiary = ColorToken(
        light: RGBA(hex: 0x76737A), dark: RGBA(hex: 0x8B8890),
        lightContrast: RGBA(hex: 0x4C4A4F), darkContrast: RGBA(hex: 0xBDBAC1))

    // Accent: a deep violet-maroon. `accent` is for text, glyphs and selection marks on a
    // background; `accentFill` is a filled control with `onAccent` content.
    public static let accent = ColorToken(
        light: RGBA(hex: 0x6B1D4F), dark: RGBA(hex: 0xD993BF),
        lightContrast: RGBA(hex: 0x4A0F35), darkContrast: RGBA(hex: 0xEDB9D8))
    public static let accentFill = ColorToken(
        light: RGBA(hex: 0x6B1D4F), dark: RGBA(hex: 0x8A2C67),
        lightContrast: RGBA(hex: 0x4A0F35), darkContrast: RGBA(hex: 0x76225A))
    public static let onAccent = ColorToken(RGBA(hex: 0xFFFFFF))
    /// A wash behind the selected sidebar row and accent badges.
    public static let accentSoft = ColorToken(
        light: RGBA(hex: 0x6B1D4F, alpha: 0.09), dark: RGBA(hex: 0xD993BF, alpha: 0.16))

    // Status.
    public static let success = ColorToken(light: RGBA(hex: 0x23704A), dark: RGBA(hex: 0x74CC9C))
    public static let warning = ColorToken(light: RGBA(hex: 0x8A5300), dark: RGBA(hex: 0xEDB14A))
    public static let danger = ColorToken(light: RGBA(hex: 0xA6261F), dark: RGBA(hex: 0xFF8A7F))

    // The pill floats over other apps' content, so it is the same dark capsule in both appearances.
    public static let pillBackground = ColorToken(
        RGBA(hex: 0x121113, alpha: 0.90), contrast: RGBA(hex: 0x000000))
    public static let pillBackgroundResting = ColorToken(
        RGBA(hex: 0x121113, alpha: 0.56), contrast: RGBA(hex: 0x000000, alpha: 0.85))
    public static let pillStroke = ColorToken(
        RGBA(hex: 0xFFFFFF, alpha: 0.16), contrast: RGBA(hex: 0xFFFFFF, alpha: 0.7))
    public static let pillStrokeResting = ColorToken(
        RGBA(hex: 0xFFFFFF, alpha: 0.28), contrast: RGBA(hex: 0xFFFFFF, alpha: 0.8))
    public static let pillContent = ColorToken(RGBA(hex: 0xFFFFFF))
    public static let pillContentMuted = ColorToken(
        RGBA(hex: 0xFFFFFF, alpha: 0.64), contrast: RGBA(hex: 0xFFFFFF, alpha: 0.9))
    /// Round buttons inside the pill.
    public static let pillControl = ColorToken(RGBA(hex: 0xFFFFFF, alpha: 0.18))
    /// The stop button and the live recording mark: the accent, lifted so it reads on the dark capsule.
    public static let pillLive = ColorToken(RGBA(hex: 0xC2468F))
    public static let pillError = ColorToken(RGBA(hex: 0xFF8A7F))
    public static let pillWarning = ColorToken(RGBA(hex: 0xEDB14A))

    /// Every token by name, for the tests and the documentation table.
    public static let all: [(name: String, token: ColorToken)] = [
        ("window", window), ("sidebar", sidebar), ("surface", surface), ("surfaceSunken", surfaceSunken),
        ("separator", separator), ("textPrimary", textPrimary), ("textSecondary", textSecondary),
        ("textTertiary", textTertiary), ("accent", accent), ("accentFill", accentFill), ("onAccent", onAccent),
        ("accentSoft", accentSoft), ("success", success), ("warning", warning), ("danger", danger),
        ("pillBackground", pillBackground), ("pillBackgroundResting", pillBackgroundResting),
        ("pillStroke", pillStroke), ("pillStrokeResting", pillStrokeResting), ("pillContent", pillContent),
        ("pillContentMuted", pillContentMuted), ("pillControl", pillControl), ("pillLive", pillLive),
        ("pillError", pillError), ("pillWarning", pillWarning),
    ]
}

extension ColorToken {
    /// A colour that is the same in light and dark and changes only under Increase Contrast.
    init(_ fixed: RGBA, contrast: RGBA) {
        self.init(light: fixed, dark: fixed, lightContrast: contrast, darkContrast: contrast)
    }
}

/// A font weight, named as SF names them.
public enum TypeWeight: String, Sendable, CaseIterable {
    case light, regular, medium, semibold
}

/// One step of the type scale. The face is always the system font (SF Pro; SF Mono when `monospaced`).
public struct TypeStyle: Sendable, Equatable {
    /// Points.
    public let size: Double
    public let weight: TypeWeight
    /// Extra space between lines, points.
    public let lineSpacing: Double
    /// Letter spacing, points.
    public let tracking: Double
    public let monospaced: Bool

    public init(
        size: Double, weight: TypeWeight, lineSpacing: Double = 0, tracking: Double = 0, monospaced: Bool = false
    ) {
        self.size = size
        self.weight = weight
        self.lineSpacing = lineSpacing
        self.tracking = tracking
        self.monospaced = monospaced
    }
}

/// The type scale. Large text is light, small text is regular or medium: weight falls as size grows.
public enum TypeScale {
    /// Onboarding step titles.
    public static let display = TypeStyle(size: 26, weight: .light, tracking: -0.3)
    /// Page titles in the main window.
    public static let title = TypeStyle(size: 20, weight: .regular, tracking: -0.2)
    /// Section headings and card titles.
    public static let heading = TypeStyle(size: 13, weight: .semibold)
    public static let body = TypeStyle(size: 13, weight: .regular, lineSpacing: 2)
    /// Row labels, buttons, the selected sidebar row.
    public static let bodyEmphasis = TypeStyle(size: 13, weight: .medium)
    /// Explanations under a row or a title.
    public static let callout = TypeStyle(size: 12, weight: .regular, lineSpacing: 2)
    /// Timestamps, footnotes, section labels.
    public static let caption = TypeStyle(size: 11, weight: .regular, lineSpacing: 1)
    /// Text inside the pill.
    public static let pill = TypeStyle(size: 12, weight: .medium)
    /// Key caps, paths, versions.
    public static let mono = TypeStyle(size: 12, weight: .regular, monospaced: true)

    public static let all: [(name: String, style: TypeStyle)] = [
        ("display", display), ("title", title), ("heading", heading), ("body", body), ("bodyEmphasis", bodyEmphasis),
        ("callout", callout), ("caption", caption), ("pill", pill), ("mono", mono),
    ]
}

/// Spacing steps in points, on a 4 pt grid (2 pt for hairline gaps).
public enum Spacing {
    public static let xxs = 2.0
    public static let xs = 4.0
    public static let sm = 8.0
    public static let md = 12.0
    public static let lg = 16.0
    public static let xl = 24.0
    public static let xxl = 32.0
    public static let xxxl = 48.0

    public static let all = [xxs, xs, sm, md, lg, xl, xxl, xxxl]
}

/// Corner radii in points. Capsules (the pill, badges, pill buttons) use their own shape, not a radius.
public enum Radius {
    /// Key caps, small badges.
    public static let xs = 4.0
    /// Buttons, text fields, sidebar rows.
    public static let sm = 6.0
    /// Cards and grouped rows.
    public static let md = 10.0
    /// Panels inside a window, the app icon tile in About.
    public static let lg = 14.0

    public static let all = [xs, sm, md, lg]
}

/// A drop shadow.
public struct Shadow: Sendable, Equatable {
    /// Opacity of black, 0...1.
    public let opacity: Double
    /// Blur radius, points.
    public let radius: Double
    /// Downward offset, points.
    public let y: Double
}

/// Elevation levels. Dark surfaces separate by lightness more than by shadow, so dark shadows are
/// stronger but only the floating levels use them.
public enum Elevation: Int, Sendable, CaseIterable {
    /// Flush with its background: sidebar rows, plain rows.
    case flat
    /// Cards on the window background.
    case card
    /// Things that float inside a window: popovers, the hovered history actions.
    case raised
    /// Things that float over other apps: the pill.
    case floating

    public func shadow(isDark: Bool) -> Shadow {
        switch self {
        case .flat: Shadow(opacity: 0, radius: 0, y: 0)
        case .card: Shadow(opacity: isDark ? 0.24 : 0.05, radius: 2, y: 1)
        case .raised: Shadow(opacity: isDark ? 0.36 : 0.10, radius: 10, y: 4)
        case .floating: Shadow(opacity: isDark ? 0.44 : 0.26, radius: 14, y: 5)
        }
    }
}

/// How something moves between two states.
public enum MotionCurve: Sendable, Equatable {
    /// Ease-out over `duration` seconds.
    case easeOut(duration: Double)
    case spring(MotionSpring)
}

/// The motion tokens. With Reduce Motion nothing springs, slides or scales: every change is a
/// short cross-fade, and `moves` is false so views drop offsets and scale effects.
public struct Motion: Sendable, Equatable {
    /// Hover and press feedback, content swaps inside the pill.
    public let quick: MotionCurve
    /// Selection changes, rows appearing, page changes in the main window.
    public let standard: MotionCurve
    /// Size and shape changes: the pill between phases, onboarding steps.
    public let expressive: MotionCurve
    /// Whether views may translate or scale during a change.
    public let moves: Bool

    public init(reduceMotion: Bool) {
        if reduceMotion {
            quick = .easeOut(duration: 0.12)
            standard = .easeOut(duration: 0.2)
            expressive = .easeOut(duration: 0.2)
            moves = false
        } else {
            quick = .easeOut(duration: 0.14)
            standard = .spring(MotionSpring(response: 0.3, dampingFraction: 0.9))
            expressive = .spring(MotionSpring(response: 0.34, dampingFraction: 0.78))
            moves = true
        }
    }

    /// Seconds a curve takes to settle, for sequencing one change after another.
    public static func settleTime(_ curve: MotionCurve) -> Double {
        switch curve {
        case .easeOut(let duration): duration
        case .spring(let spring): spring.response * (2 - spring.dampingFraction)
        }
    }
}

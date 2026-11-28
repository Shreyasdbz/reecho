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

/// The colours Reecho defines itself. Windows take every neutral, text and status colour from the
/// system (semantic colours and materials), so the palette is only the accent, which is the app's
/// identity, and the pill, which floats over other apps and cannot follow a window's appearance.
public enum Palette {
    /// The app's accent colour, a deep violet-maroon; the system tints selection, switches, default
    /// buttons and links with it. The asset catalog's `AccentColor` holds the same values (a test
    /// compares them). The choice is explained in docs/design/design-system.md.
    public static let accent = ColorToken(
        light: RGBA(hex: 0x8A2C67), dark: RGBA(hex: 0xC76AA6),
        lightContrast: RGBA(hex: 0x6B1D4F), darkContrast: RGBA(hex: 0xE3A3CB))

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

    /// Every token by name, for the tests.
    public static let all: [(name: String, token: ColorToken)] = [
        ("accent", accent), ("pillBackground", pillBackground), ("pillBackgroundResting", pillBackgroundResting),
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

/// Spacing steps in points, on a 4 pt grid (2 pt for hairline gaps), for the few places the system
/// does not lay out: inside the pill and the setup window. Forms, lists and toolbars keep the
/// system's own spacing.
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

/// A drop shadow.
public struct Shadow: Sendable, Equatable {
    /// Opacity of black, 0...1.
    public let opacity: Double
    /// Blur radius, points.
    public let radius: Double
    /// Downward offset, points.
    public let y: Double
}

/// Elevation levels. Windows, sheets and menus get their shadows from the system; only the pill,
/// which is drawn by hand, needs one.
public enum Elevation: Int, Sendable, CaseIterable {
    /// Flush with what is behind it: the resting pill.
    case flat
    /// Floating over other apps: the pill around a dictation.
    case floating

    public func shadow(isDark: Bool) -> Shadow {
        switch self {
        case .flat: Shadow(opacity: 0, radius: 0, y: 0)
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

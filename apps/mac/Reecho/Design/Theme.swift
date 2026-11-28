// Theme.swift
// Turns the design tokens of ReechoCore into SwiftUI and AppKit types. Views
// take every colour, font, radius, shadow and animation from here; none
// states a value of its own. Design: docs/design/design-system.md.

import AppKit
import ReechoCore
import SwiftUI

extension NSColor {
    /// A colour that follows the appearance it is drawn in, including Increase Contrast.
    convenience init(_ token: ColorToken) {
        self.init(name: nil) { appearance in
            let match = appearance.bestMatch(from: [
                .aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
            ])
            let scheme = ReechoCore.ColorScheme(
                isDark: match == .darkAqua || match == .accessibilityHighContrastDarkAqua,
                increasedContrast: match == .accessibilityHighContrastAqua
                    || match == .accessibilityHighContrastDarkAqua)
            let colour = token.resolved(scheme)
            return NSColor(srgbRed: colour.red, green: colour.green, blue: colour.blue, alpha: colour.alpha)
        }
    }
}

extension Color {
    init(_ token: ColorToken) {
        self.init(nsColor: NSColor(token))
    }
}

extension Font {
    /// The system font for a step of the type scale.
    static func token(_ style: TypeStyle) -> Font {
        let weight: Font.Weight =
            switch style.weight {
            case .light: .light
            case .regular: .regular
            case .medium: .medium
            case .semibold: .semibold
            }
        return .system(size: style.size, weight: weight, design: style.monospaced ? .monospaced : .default)
    }
}

extension Animation {
    init(_ curve: MotionCurve) {
        switch curve {
        case .easeOut(let duration): self = .easeOut(duration: duration)
        case .spring(let spring): self = .spring(response: spring.response, dampingFraction: spring.dampingFraction)
        }
    }
}

extension AppearanceChoice {
    /// The AppKit appearance to force, or `nil` to follow the system.
    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

private struct ElevationModifier: ViewModifier {
    let level: Elevation
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shadow = level.shadow(isDark: colorScheme == .dark)
        content.shadow(color: .black.opacity(shadow.opacity), radius: shadow.radius, y: shadow.y)
    }
}

extension View {
    /// Font, tracking, line spacing and colour of a type style.
    func textStyle(_ style: TypeStyle, _ color: ColorToken = Palette.textPrimary) -> some View {
        font(.token(style)).tracking(style.tracking).lineSpacing(style.lineSpacing).foregroundStyle(Color(color))
    }

    /// The shadow of an elevation level.
    func elevation(_ level: Elevation) -> some View {
        modifier(ElevationModifier(level: level))
    }
}

/// The motion tokens for the current Reduce Motion setting.
struct MotionReader<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewBuilder let content: (Motion) -> Content

    var body: some View {
        content(Motion(reduceMotion: reduceMotion))
    }
}

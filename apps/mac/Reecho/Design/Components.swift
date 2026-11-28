// Components.swift
// The shared building blocks of every window: cards, setting rows, buttons,
// key caps, badges and status marks. They take their look from the tokens
// (Theme.swift), so a surface built from them needs no styling of its own.

import ReechoCore
import SwiftUI

/// A group of rows on a raised surface, with an optional heading above it.
struct Card<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if let title {
                Text(title.uppercased())
                    .textStyle(TypeScale.caption, Palette.textTertiary)
                    .tracking(0.6)
                    .padding(.leading, Spacing.xs)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(Palette.surface), in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                        .strokeBorder(Color(Palette.separator))
                )
                .elevation(.card)
        }
    }
}

/// One row of a card: a label and an explanation on the left, a control on the right.
struct SettingRow<Control: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder let control: Control

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title).textStyle(TypeScale.bodyEmphasis)
                if let detail {
                    Text(detail).textStyle(TypeScale.callout, Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: Spacing.lg)
            control
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .accessibilityElement(children: .combine)
    }
}

/// The hairline between two rows of a card.
struct RowDivider: View {
    var body: some View {
        Rectangle().fill(Color(Palette.separator)).frame(height: 1).padding(.leading, Spacing.lg)
    }
}

/// A block of text inside a card.
struct RowText: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title).textStyle(TypeScale.bodyEmphasis)
            Text(detail).textStyle(TypeScale.callout, Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The button styles: one filled accent button per surface at most, neutral for the rest.
struct ReechoButtonStyle: ButtonStyle {
    enum Kind {
        /// Filled with the accent: the one main action of a surface.
        case primary
        /// Neutral, outlined.
        case secondary
        /// Text only, for destructive or minor actions.
        case quiet
        case destructive
    }

    var kind = Kind.secondary
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
        configuration.label
            .textStyle(TypeScale.bodyEmphasis, foreground)
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.xs + Spacing.xxs)
            .background(background(pressed: configuration.isPressed), in: shape)
            .overlay(shape.strokeBorder(kind == .secondary ? Color(Palette.separator) : .clear))
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(shape)
            .animation(Animation(Motion(reduceMotion: reduceMotion).quick), value: configuration.isPressed)
    }

    private var foreground: ColorToken {
        switch kind {
        case .primary: Palette.onAccent
        case .secondary, .quiet: Palette.textPrimary
        case .destructive: Palette.danger
        }
    }

    private func background(pressed: Bool) -> Color {
        switch kind {
        case .primary: Color(Palette.accentFill).opacity(pressed ? 0.82 : 1)
        case .secondary: Color(pressed ? Palette.surfaceSunken : Palette.surface)
        case .quiet, .destructive: pressed ? Color(Palette.surfaceSunken) : .clear
        }
    }
}

extension ButtonStyle where Self == ReechoButtonStyle {
    static var reechoPrimary: ReechoButtonStyle { ReechoButtonStyle(kind: .primary) }
    static var reechoSecondary: ReechoButtonStyle { ReechoButtonStyle(kind: .secondary) }
    static var reechoQuiet: ReechoButtonStyle { ReechoButtonStyle(kind: .quiet) }
    static var reechoDestructive: ReechoButtonStyle { ReechoButtonStyle(kind: .destructive) }
}

/// Keys drawn as key caps: "fn or ⌃⌥" becomes two caps with "or" between them.
struct KeyCaps: View {
    let keys: String

    var body: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(Array(keys.components(separatedBy: " ").enumerated()), id: \.offset) { _, part in
                if part == "or" {
                    Text(part).textStyle(TypeScale.caption, Palette.textTertiary)
                } else {
                    Text(part)
                        .textStyle(TypeScale.mono)
                        .padding(.horizontal, Spacing.sm - Spacing.xxs)
                        .padding(.vertical, Spacing.xxs)
                        .background(
                            Color(Palette.surfaceSunken),
                            in: RoundedRectangle(cornerRadius: Radius.xs, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: Radius.xs, style: .continuous)
                                .strokeBorder(Color(Palette.separator)))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(keys)
    }
}

/// A small capsule label: a status or a licence.
struct Badge: View {
    let text: String
    var color = Palette.textSecondary
    var filled = false

    var body: some View {
        Text(text)
            .textStyle(TypeScale.caption, color)
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xxs)
            .background(filled ? Color(Palette.accentSoft) : Color(Palette.surfaceSunken), in: Capsule())
    }
}

/// A coloured dot with a line of text: ready, working, wrong.
struct StatusMark: View {
    enum Kind {
        case good, working, bad, neutral
    }

    let kind: Kind
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Image(systemName: symbol).foregroundStyle(Color(color)).font(.token(TypeScale.body))
                .accessibilityHidden(true)
            Text(text).textStyle(TypeScale.body).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var symbol: String {
        switch kind {
        case .good: "checkmark.circle.fill"
        case .working: "circle.dotted"
        case .bad: "exclamationmark.circle.fill"
        case .neutral: "circle.dashed"
        }
    }

    private var color: ColorToken {
        switch kind {
        case .good: Palette.success
        case .working: Palette.accent
        case .bad: Palette.danger
        case .neutral: Palette.textTertiary
        }
    }
}

/// A centred message for a page or list with nothing in it.
struct EmptyState: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: Spacing.sm) {
            Image(systemName: symbol)
                .font(.token(TypeScale.display))
                .foregroundStyle(Color(Palette.textTertiary))
                .padding(.bottom, Spacing.xs)
                .accessibilityHidden(true)
            Text(title).textStyle(TypeScale.heading)
            Text(detail)
                .textStyle(TypeScale.callout, Palette.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: Layout.readableWidth * 0.6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(Spacing.xxl)
    }
}

/// A link styled as accent text with an arrow.
struct TextLink: View {
    let title: String
    let url: String

    var body: some View {
        if let destination = URL(string: url) {
            Link(destination: destination) {
                HStack(spacing: Spacing.xs) {
                    Text(title)
                    Image(systemName: "arrow.up.right").imageScale(.small)
                }
                .textStyle(TypeScale.bodyEmphasis, Palette.accent)
            }
            .accessibilityHint("Opens in your browser")
        }
    }
}

/// Fixed sizes of windows and their parts, in points. Built from the spacing scale where they
/// are a multiple of it.
enum Layout {
    static let mainWindowSize = CGSize(width: 900, height: 620)
    static let mainWindowMinimum = CGSize(width: 780, height: 520)
    /// Sliders and level meters in a form row.
    static let controlWidth = 160.0
    static let sidebarWidth = 216.0
    /// Room for the window's close, minimise and zoom buttons above the sidebar.
    static let titleBarInset = Spacing.xxxl + Spacing.xs
    /// The widest a column of settings grows.
    static let readableWidth = 640.0
    static let onboardingSize = CGSize(width: 540, height: 460)
    static let menuWidth = 300.0
    /// Sidebar and menu symbols.
    static let symbolWidth = 20.0
    /// The app icon on the About page and in setup.
    static let iconSize = 72.0
}

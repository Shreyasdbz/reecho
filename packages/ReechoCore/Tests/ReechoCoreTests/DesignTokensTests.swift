// DesignTokensTests.swift
// The design tokens hold together: text is readable on every background in
// every appearance, Increase Contrast never lowers contrast, the scales are
// ordered, and Reduce Motion removes movement.

import Testing

@testable import ReechoCore

@Suite struct DesignTokensTests {
    private let backgrounds = [Palette.window, Palette.sidebar, Palette.surface, Palette.surfaceSunken]

    @Test func readsHexColours() {
        let colour = RGBA(hex: 0x6B1D4F, alpha: 0.5)
        #expect(abs(colour.red - 107.0 / 255) < 1e-9 && abs(colour.green - 29.0 / 255) < 1e-9)
        #expect(abs(colour.blue - 79.0 / 255) < 1e-9 && colour.alpha == 0.5)
        #expect(colour.opacity(1).alpha == 1)
        let white = RGBA(hex: 0xFFFFFF)
        let black = RGBA(hex: 0x000000)
        #expect(abs(white.contrast(with: black) - 21) < 0.01)
        #expect(abs(white.contrast(with: white) - 1) < 1e-9)
        // Half-transparent black over white is mid grey.
        #expect(abs(black.opacity(0.5).over(white).red - 0.5) < 1e-9)
        #expect(black.opacity(0.5).contrast(with: white, over: white) < 21)
    }

    @Test func textIsReadableOnEveryBackground() {
        for scheme in ColorScheme.all {
            for background in backgrounds.map({ $0.resolved(scheme) }) {
                #expect(Palette.textPrimary.resolved(scheme).contrast(with: background) >= 7)
                #expect(Palette.textSecondary.resolved(scheme).contrast(with: background) >= 4.5)
                #expect(Palette.accent.resolved(scheme).contrast(with: background) >= 4.5)
                for status in [Palette.success, Palette.warning, Palette.danger] {
                    #expect(status.resolved(scheme).contrast(with: background) >= 4.5)
                }
                // Tertiary text is for placeholders and footnotes: the 3:1 of large or incidental text.
                #expect(Palette.textTertiary.resolved(scheme).contrast(with: background) >= 3)
            }
            #expect(
                Palette.onAccent.resolved(scheme).contrast(with: Palette.accentFill.resolved(scheme)) >= 4.5)
            // The selected sidebar row: accent text on the accent wash over the sidebar.
            let wash = Palette.accentSoft.resolved(scheme).over(Palette.sidebar.resolved(scheme))
            #expect(Palette.accent.resolved(scheme).contrast(with: wash) >= 4.5)
        }
    }

    @Test func thePillIsReadableOverAnyContent() {
        for scheme in ColorScheme.all {
            for behind in [RGBA(hex: 0xFFFFFF), RGBA(hex: 0x000000)] {
                let capsule = Palette.pillBackground.resolved(scheme).over(behind)
                for content in [Palette.pillContent, Palette.pillContentMuted, Palette.pillError, Palette.pillWarning] {
                    #expect(content.resolved(scheme).over(capsule).contrast(with: capsule) >= 4.5)
                }
                #expect(Palette.pillContent.resolved(scheme).contrast(with: Palette.pillLive.resolved(scheme)) >= 3)
            }
        }
    }

    @Test func increaseContrastNeverLowersContrast() {
        for dark in [false, true] {
            let normal = ColorScheme(isDark: dark)
            let high = ColorScheme(isDark: dark, increasedContrast: true)
            let window = Palette.window
            for token in [Palette.textPrimary, Palette.textSecondary, Palette.textTertiary, Palette.accent] {
                #expect(
                    token.resolved(high).contrast(with: window.resolved(high))
                        > token.resolved(normal).contrast(with: window.resolved(normal)))
            }
            #expect(Palette.separator.resolved(high).alpha > Palette.separator.resolved(normal).alpha)
            #expect(Palette.window.resolved(high) == Palette.window.resolved(normal))
        }
        #expect(ColorScheme.all.count == 4 && Set(ColorScheme.all).count == 4)
    }

    @Test func theAccentIsAVioletMaroonAndNeutralsAreNeutral() {
        for scheme in ColorScheme.all {
            let accent = Palette.accentFill.resolved(scheme)
            #expect(accent.red > accent.blue && accent.blue > accent.green)
            for neutral in backgrounds + [Palette.textPrimary, Palette.textSecondary, Palette.textTertiary] {
                let colour = neutral.resolved(scheme)
                let spread = max(colour.red, colour.green, colour.blue) - min(colour.red, colour.green, colour.blue)
                #expect(spread < 0.04)
            }
        }
        #expect(Set(Palette.all.map(\.name)).count == Palette.all.count)
    }

    @Test func scalesAreOrdered() {
        #expect(Spacing.all == Spacing.all.sorted() && Set(Spacing.all).count == Spacing.all.count)
        #expect(Spacing.all.dropFirst().allSatisfy { $0.truncatingRemainder(dividingBy: 4) == 0 })
        #expect(Radius.all == Radius.all.sorted() && Set(Radius.all).count == Radius.all.count)
        #expect(TypeScale.all.allSatisfy { $0.style.size >= 11 })
        #expect(TypeScale.display.size > TypeScale.title.size && TypeScale.title.size > TypeScale.body.size)
        // Weight falls as size grows.
        #expect(TypeScale.display.weight == .light && TypeScale.heading.weight == .semibold)
        #expect(TypeScale.mono.monospaced && !TypeScale.body.monospaced)
        #expect(TypeStyle(size: 12, weight: .regular).lineSpacing == 0)
        #expect(TypeWeight.allCases.count == 4)
    }

    @Test func elevationRises() {
        for dark in [false, true] {
            let shadows = Elevation.allCases.map { $0.shadow(isDark: dark) }
            #expect(shadows[0] == Shadow(opacity: 0, radius: 0, y: 0))
            for (lower, upper) in zip(shadows, shadows.dropFirst()) {
                #expect(upper.opacity > lower.opacity && upper.radius > lower.radius && upper.y > lower.y)
            }
        }
        #expect(Elevation.raised.shadow(isDark: true).opacity > Elevation.raised.shadow(isDark: false).opacity)
    }

    @Test func reduceMotionRemovesMovement() {
        let full = Motion(reduceMotion: false)
        let reduced = Motion(reduceMotion: true)
        #expect(full.moves && !reduced.moves)
        for curve in [reduced.quick, reduced.standard, reduced.expressive] {
            guard case .easeOut(let duration) = curve else {
                Issue.record("Reduce Motion must not spring")
                continue
            }
            #expect(duration <= 0.2)
        }
        guard case .spring(let spring) = full.expressive else {
            Issue.record("the expressive curve is a spring")
            return
        }
        #expect(spring.dampingFraction < 1)
        #expect(Motion.settleTime(full.expressive) > Motion.settleTime(full.quick))
        #expect(Motion.settleTime(.easeOut(duration: 0.3)) == 0.3)
        // The pill takes its spring and fades from the same tokens.
        #expect(PillMotion(reduceMotion: false).resize == spring)
        #expect(PillMotion(reduceMotion: true).resize == nil)
        #expect(PillMotion(reduceMotion: true).contentFade == 0.2)
        #expect(PillMotion(reduceMotion: false).contentFade == 0.14)
    }
}

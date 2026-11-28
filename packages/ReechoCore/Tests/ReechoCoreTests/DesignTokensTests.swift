// DesignTokensTests.swift
// The design tokens hold together: text is readable on every background in
// every appearance, Increase Contrast never lowers contrast, the scales are
// ordered, and Reduce Motion removes movement.

import Foundation
import Testing

@testable import ReechoCore

@Suite struct DesignTokensTests {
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

    /// The system's window backgrounds the accent is drawn on as text (links, borderless buttons):
    /// window and grouped-form rows in light, the same in dark.
    private let lightBackgrounds = [RGBA(hex: 0xFFFFFF), RGBA(hex: 0xECECEC)]
    private let darkBackgrounds = [RGBA(hex: 0x1E1E1E)]

    @Test func theAccentReadsAsTextAndAsAFill() {
        let white = RGBA(hex: 0xFFFFFF)
        for contrast in [false, true] {
            let light = Palette.accent.resolved(ColorScheme(isDark: false, increasedContrast: contrast))
            let dark = Palette.accent.resolved(ColorScheme(isDark: true, increasedContrast: contrast))
            for background in lightBackgrounds { #expect(light.contrast(with: background) >= 4.5) }
            for background in darkBackgrounds { #expect(dark.contrast(with: background) >= 4.5) }
            // White on the accent as a fill: selected rows, the default button, a switch that is on.
            #expect(white.contrast(with: light) >= 4.5)
        }
        // In dark the fill is also the text colour, so it sits where the system's own dark accents do:
        // large-text contrast for white on it, never below the system purple (3.5).
        #expect(white.contrast(with: Palette.accent.dark) >= 3.4)
        // A fill must stand out from the window it is on.
        #expect(Palette.accent.dark.contrast(with: darkBackgrounds[0]) >= 3)
    }

    @Test func theAssetCatalogAccentMatchesTheToken() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("apps/mac/Reecho/Assets.xcassets/AccentColor.colorset/Contents.json")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let colours = try #require(json?["colors"] as? [[String: Any]])
        #expect(colours.count == 4)
        for entry in colours {
            let appearances = (entry["appearances"] as? [[String: String]] ?? []).compactMap { $0["value"] }
            let scheme = ColorScheme(
                isDark: appearances.contains("dark"), increasedContrast: appearances.contains("high"))
            let components = try #require((entry["color"] as? [String: Any])?["components"] as? [String: String])
            let expected = Palette.accent.resolved(scheme)
            for (name, value) in [("red", expected.red), ("green", expected.green), ("blue", expected.blue)] {
                #expect(components[name] == String(format: "0x%02X", Int((value * 255).rounded())))
            }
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

    @Test func increaseContrastNeverLowersContrast() throws {
        let backgrounds = [false: lightBackgrounds[0], true: darkBackgrounds[0]]
        for dark in [false, true] {
            let background = try #require(backgrounds[dark])
            let normal = Palette.accent.resolved(ColorScheme(isDark: dark))
            let high = Palette.accent.resolved(ColorScheme(isDark: dark, increasedContrast: true))
            #expect(high.contrast(with: background) > normal.contrast(with: background))
        }
        #expect(ColorScheme.all.count == 4 && Set(ColorScheme.all).count == 4)
    }

    @Test func theAccentIsAVioletMaroon() {
        for scheme in ColorScheme.all {
            let accent = Palette.accent.resolved(scheme)
            #expect(accent.red > accent.blue && accent.blue > accent.green)
        }
        #expect(Set(Palette.all.map(\.name)).count == Palette.all.count)
    }

    @Test func scalesAreOrdered() {
        #expect(Spacing.all == Spacing.all.sorted() && Set(Spacing.all).count == Spacing.all.count)
        #expect(Spacing.all.dropFirst().allSatisfy { $0.truncatingRemainder(dividingBy: 4) == 0 })
    }

    @Test func onlyTheFloatingPillCastsAShadow() {
        for dark in [false, true] {
            #expect(Elevation.flat.shadow(isDark: dark) == Shadow(opacity: 0, radius: 0, y: 0))
            #expect(Elevation.floating.shadow(isDark: dark).opacity > 0)
        }
        #expect(Elevation.floating.shadow(isDark: true).opacity > Elevation.floating.shadow(isDark: false).opacity)
        #expect(Elevation.allCases.count == 2)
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

// Layout.swift
// Fixed sizes of windows and their parts. Everything else in a window is a
// system control laid out by the system.

import ReechoCore
import SwiftUI

/// Sizes in points.
enum Layout {
    static let mainWindowSize = CGSize(width: 780, height: 560)
    static let mainWindowMinimum = CGSize(width: 660, height: 420)
    /// Sliders and level meters in a form row.
    static let controlWidth = 160.0
    static let onboardingSize = CGSize(width: 520, height: 440)
    /// The app icon on the About page and in setup.
    static let iconSize = 64.0
}

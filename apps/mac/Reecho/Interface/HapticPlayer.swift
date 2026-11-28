// HapticPlayer.swift
// Plays the haptic patterns ReechoCore chooses. macOS delivers them to a
// Force Touch trackpad the user is touching and nowhere else, so on other
// hardware this does nothing.

import AppKit
import ReechoCore

@MainActor
final class HapticPlayer {
    func play(_ pattern: HapticPattern) {
        let systemPattern: NSHapticFeedbackManager.FeedbackPattern =
            switch pattern {
            case .alignment: .alignment
            case .levelChange: .levelChange
            case .generic: .generic
            }
        NSHapticFeedbackManager.defaultPerformer.perform(systemPattern, performanceTime: .now)
    }
}

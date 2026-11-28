// Haptics.swift
// Which haptic pattern a session transition gives. The app plays it through
// NSHapticFeedbackManager, which is only felt on a Force Touch trackpad while
// a finger rests on it; elsewhere it does nothing, so haptics never replace
// the pill or the sounds (docs/design/design-system.md).

/// The patterns macOS offers.
public enum HapticPattern: String, Sendable, CaseIterable {
    /// A light tick: something settled into place.
    case alignment
    /// A firmer click: a mode changed.
    case levelChange
    /// The plain tap, used for failure.
    case generic
}

/// Chooses the haptic for a session transition.
public enum HapticPlan {
    /// - Parameter capturesAudio: `false` for paste-last and debug insertions, which have no recording.
    /// - Returns: The pattern to play, or `nil` for a transition that is not felt.
    public static func pattern(for transition: DictationTransition, capturesAudio: Bool = true) -> HapticPattern? {
        switch (transition.from, transition.to) {
        case (_, .failed): .generic
        case (_, .recording): capturesAudio ? .levelChange : nil
        case (.recording, .processing): capturesAudio ? .levelChange : nil
        case (.inserting, .idle): .alignment
        default: nil
        }
    }
}

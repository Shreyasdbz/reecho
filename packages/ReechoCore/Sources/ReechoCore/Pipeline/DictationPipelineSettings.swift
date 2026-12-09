// Describes the dictation stages and the preferences that can disable them.

/// The ordered stages shown in Dictation Pipeline settings.
public enum DictationPipelineStep: String, CaseIterable, Identifiable, Sendable {
    case resample = "resample"
    case trim = "edge-trim"
    case speech = "speech-engine"
    case snippets = "spoken-snippets"
    case formatting = "rule-formatter"
    case cleanup = "local-cleanup"
    case dictionary = "vocabulary"

    public var id: String { rawValue }

    public static func visibleSteps(includeExperimentalCleanup: Bool = false) -> [Self] {
        includeExperimentalCleanup ? allCases : allCases.filter { $0 != .cleanup }
    }

    public var title: String {
        switch self {
        case .resample: "Prepare Audio"
        case .trim: "Trim Silence"
        case .speech: "Recognize Speech"
        case .snippets: "Expand Spoken Snippets"
        case .formatting: "Format Text"
        case .cleanup: "Clean Up Text"
        case .dictionary: "Apply Dictionary"
        }
    }

    public var canDisable: Bool {
        switch self {
        case .resample, .speech: false
        case .trim, .snippets, .formatting, .cleanup, .dictionary: true
        }
    }
}

/// Overrides for a dictation graph; unknown and required stage IDs are ignored.
public struct DictationPipelineSettings: Sendable {
    public let disabledSteps: Set<DictationPipelineStep>
    public let cleanupEnabled: Bool

    public init(disabledStageIDs: [String] = [], cleanupEnabled: Bool = false) {
        disabledSteps = Set(disabledStageIDs.compactMap(DictationPipelineStep.init(rawValue:)).filter(\.canDisable))
        self.cleanupEnabled = cleanupEnabled
    }

    func apply(to slots: [StageSlot]) -> [StageSlot] {
        slots.map { slot in
            guard let step = DictationPipelineStep(rawValue: slot.stage.id),
                disabledSteps.contains(step)
                    || (step == .cleanup && (!cleanupEnabled || disabledSteps.contains(.formatting)))
            else { return slot }
            var slot = slot
            slot.isEnabled = false
            return slot
        }
    }
}

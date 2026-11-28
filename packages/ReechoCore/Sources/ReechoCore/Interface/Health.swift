// Health.swift
// What is wrong with the things dictation depends on (microphone, permissions,
// speech model, history) and how the user fixes each one. The pill and the
// menu both render from the same list, so they cannot disagree.

/// Whether the user has let the app use something.
public enum PermissionStatus: Sendable, Equatable {
    case notDetermined
    case granted
    case denied
}

/// What the health checks look at. The app target fills this in from the system.
public struct HealthFacts: Sendable, Equatable {
    public var microphone: PermissionStatus
    /// Whether an audio input device is connected.
    public var hasMicrophone: Bool
    public var hotkey: HotkeyPermissionState
    public var engine: SpeechEngineStatus
    /// Why the history is not written to disk, when it is not.
    public var historyError: String?

    public init(
        microphone: PermissionStatus = .granted, hasMicrophone: Bool = true,
        hotkey: HotkeyPermissionState = .granted, engine: SpeechEngineStatus = .ready, historyError: String? = nil
    ) {
        self.microphone = microphone
        self.hasMicrophone = hasMicrophone
        self.hotkey = hotkey
        self.engine = engine
        self.historyError = historyError
    }
}

/// What the app does when the user accepts the offered fix.
public enum HealthFix: Sendable, Equatable {
    /// Shows the system's microphone prompt (the permission was never decided).
    case requestMicrophone
    case openMicrophoneSettings
    case openSoundInputSettings
    /// Asks for Accessibility and opens its settings pane.
    case requestAccessibility
    /// Verifies the model files again and downloads what is missing or damaged.
    case retryModel

    /// The label of the button that runs the fix.
    public var title: String {
        switch self {
        case .requestMicrophone: "Allow Microphone…"
        case .openMicrophoneSettings: "Open Microphone Settings…"
        case .openSoundInputSettings: "Open Sound Settings…"
        case .requestAccessibility: "Allow Accessibility…"
        case .retryModel: "Download Again"
        }
    }

    /// One word for the button inside the pill.
    public var shortTitle: String {
        switch self {
        case .requestMicrophone, .requestAccessibility: "Allow"
        case .openMicrophoneSettings, .openSoundInputSettings: "Open"
        case .retryModel: "Retry"
        }
    }
}

/// One thing that is wrong, or about to be.
public enum HealthIssue: Sendable, Equatable {
    case microphoneDenied
    case microphoneNotDecided
    case microphoneMissing
    /// Neither Accessibility nor Input Monitoring: the hotkey cannot work and nothing can be inserted.
    case accessibilityMissing
    /// Input Monitoring only: the hotkey works, but keys are not consumed and insertion is limited.
    case accessibilityLimited
    /// The model is being verified, downloaded or loaded.
    case modelPreparing(SpeechEngineStatus)
    /// The model is missing or damaged and could not be restored.
    case modelUnavailable(message: String)
    case historyNotSaved(reason: String)

    /// Whether dictation cannot work until this is fixed. The pill shows blocking issues at rest.
    public var isBlocking: Bool {
        switch self {
        // With Input Monitoring alone the key is seen but the insertion chain refuses to type.
        case .microphoneDenied, .microphoneNotDecided, .microphoneMissing, .accessibilityMissing,
            .accessibilityLimited, .modelUnavailable:
            true
        case .modelPreparing, .historyNotSaved: false
        }
    }

    /// A few words, for the pill and the menu.
    public var title: String {
        switch self {
        case .microphoneDenied, .microphoneNotDecided: "Microphone access needed"
        case .microphoneMissing: "No microphone found"
        case .accessibilityMissing: "Accessibility access needed"
        case .accessibilityLimited: "Accessibility access is off"
        case .modelPreparing(let status): status.description
        case .modelUnavailable: "Speech model unavailable"
        case .historyNotSaved: "History is not being saved"
        }
    }

    /// One sentence saying what it means for the user.
    public var detail: String {
        switch self {
        case .microphoneDenied: "Reecho cannot hear you until the microphone is allowed in System Settings."
        case .microphoneNotDecided: "Reecho needs the microphone to hear what you dictate."
        case .microphoneMissing: "Connect a microphone or choose an input device in Sound settings."
        case .accessibilityMissing: "Without it Reecho cannot see the dictation key or type into other apps."
        case .accessibilityLimited:
            "The dictation key works, but Escape also reaches the app in front and some apps cannot be typed into."
        case .modelPreparing: "Dictation starts working as soon as the speech model is loaded."
        case .modelUnavailable(let message): message
        case .historyNotSaved(let reason): "Transcripts are kept for this run only: \(reason)"
        }
    }

    /// The fix to offer, when the user can do something about it.
    public var fix: HealthFix? {
        switch self {
        case .microphoneDenied: .openMicrophoneSettings
        case .microphoneNotDecided: .requestMicrophone
        case .microphoneMissing: .openSoundInputSettings
        case .accessibilityMissing, .accessibilityLimited: .requestAccessibility
        case .modelUnavailable: .retryModel
        case .modelPreparing, .historyNotSaved: nil
        }
    }
}

/// Runs the health checks.
public enum HealthReport {
    /// Everything that is wrong, most serious first: blocking issues before the rest, and within
    /// each group in the order the user has to fix them (the same order as onboarding).
    public static func issues(for facts: HealthFacts) -> [HealthIssue] {
        var issues: [HealthIssue] = []
        switch facts.microphone {
        case .denied: issues.append(.microphoneDenied)
        case .notDetermined: issues.append(.microphoneNotDecided)
        case .granted: if !facts.hasMicrophone { issues.append(.microphoneMissing) }
        }
        switch facts.hotkey {
        case .missing: issues.append(.accessibilityMissing)
        case .listenOnly: issues.append(.accessibilityLimited)
        case .granted: break
        }
        switch facts.engine {
        case .ready: break
        case .preparing: issues.append(.modelPreparing(facts.engine))
        case .failed(let message): issues.append(.modelUnavailable(message: message))
        }
        if let reason = facts.historyError { issues.append(.historyNotSaved(reason: reason)) }
        return issues.filter(\.isBlocking) + issues.filter { !$0.isBlocking }
    }

    /// The issue a failed dictation points at, so the error can offer the same fix as the health
    /// surface. `nil` when the failure has nothing to do with a health check.
    public static func issue(explaining failure: String, in issues: [HealthIssue]) -> HealthIssue? {
        let reason = failure.lowercased()
        return issues.first { issue in
            switch issue {
            case .microphoneDenied, .microphoneNotDecided, .microphoneMissing: reason.contains("microphone")
            case .accessibilityMissing, .accessibilityLimited: reason.contains("accessibility")
            case .modelUnavailable, .modelPreparing: reason.contains("model") || reason.contains("transcription")
            case .historyNotSaved: false
            }
        }
    }
}

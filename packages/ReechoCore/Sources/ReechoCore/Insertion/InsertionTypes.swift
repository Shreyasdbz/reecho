// InsertionTypes.swift
// The vocabulary of text insertion: the strategies, what is known about the
// target, the outcome of an attempt, and the protocols the app target
// implements for the parts that touch the system (Accessibility, pasteboard,
// key events). Everything that decides is in this package.

/// The ways text can be put into another app.
public enum InsertionStrategyKind: String, Sendable, CaseIterable {
    /// Sets the selected text of the focused element through the Accessibility API.
    case accessibility
    /// Writes the pasteboard and sends the paste keystroke.
    case pasteboard
    /// Types the text as synthetic Unicode key events.
    case keyEvents
}

/// Whether the element with keyboard focus takes text.
public enum FocusKind: Sendable, Equatable {
    /// A text field, text area or another element with an editable selection.
    case textInput
    /// A control that is known not to take text (a list, a button, a window); keys typed there would
    /// act as shortcuts or selection instead of text.
    case notTextInput
    /// No focused element could be read, or its role says nothing either way (custom views, web content).
    case unknown

    /// Roles of standard controls that never take text.
    static let nonTextRoles: Set<String> = [
        "AXApplication", "AXBrowser", "AXButton", "AXCheckBox", "AXDisclosureTriangle", "AXImage", "AXList",
        "AXMenu", "AXMenuBar", "AXMenuBarItem", "AXMenuButton", "AXMenuItem", "AXOutline", "AXPopUpButton",
        "AXRadioButton", "AXRow", "AXScrollArea", "AXSheet", "AXSlider", "AXTabGroup", "AXTable", "AXToolbar",
        "AXWindow",
    ]
    /// Roles of standard controls that take text.
    static let textRoles: Set<String> = ["AXComboBox", "AXTextArea", "AXTextField"]

    /// Classifies the focused element from what the Accessibility API reports about it.
    /// - Parameters:
    ///   - role: The element's role; `nil` when there is no focused element or it does not answer.
    ///   - hasSettableSelection: Whether the element's selected text can be set.
    public init(role: String?, hasSettableSelection: Bool) {
        guard let role else {
            self = .unknown
            return
        }
        if hasSettableSelection || Self.textRoles.contains(role) {
            self = .textInput
        } else {
            self = Self.nonTextRoles.contains(role) ? .notTextInput : .unknown
        }
    }
}

/// What is known about where the text would go, read just before inserting.
public struct InsertionTarget: Sendable, Equatable {
    /// Bundle identifier of the frontmost app, when known.
    public var bundleIdentifier: String?
    /// Whether the system lets this process control other apps (Accessibility). All strategies need it.
    public var isAccessibilityTrusted: Bool
    /// The focused element is a secure text field (a password field).
    public var isSecureField: Bool
    /// Some app has switched secure keyboard entry on, which the system does while a password field has focus.
    public var isSecureInputActive: Bool
    /// Whether the focused element takes text.
    public var focus: FocusKind
    /// The Accessibility role of the focused element, for the log.
    public var focusedRole: String?
    /// The accessibility identifier of the focused element, when available.
    public var focusedIdentifier: String?

    public init(
        bundleIdentifier: String? = nil,
        isAccessibilityTrusted: Bool = true,
        isSecureField: Bool = false,
        isSecureInputActive: Bool = false,
        focus: FocusKind = .unknown,
        focusedRole: String? = nil,
        focusedIdentifier: String? = nil
    ) {
        self.focusedRole = focusedRole
        self.focusedIdentifier = focusedIdentifier
        self.focus = focus
        self.bundleIdentifier = bundleIdentifier
        self.isAccessibilityTrusted = isAccessibilityTrusted
        self.isSecureField = isSecureField
        self.isSecureInputActive = isSecureInputActive
    }
}

/// The text of the focused element, when the target exposes it.
public struct FocusedText: Sendable, Equatable {
    public var value: String
    /// The selection as UTF-16 offsets into `value`; empty at a caret. `nil` when the target does not report it.
    public var selection: Range<Int>?

    public init(value: String, selection: Range<Int>? = nil) {
        self.value = value
        self.selection = selection
    }
}

/// Reads the insertion target. Implemented in the app target with the Accessibility API.
public protocol InsertionTargetInspecting: Sendable {
    /// The frontmost app and the security state of its focused element.
    func currentTarget() async -> InsertionTarget
    /// The text of the focused element, or `nil` when the target does not expose it.
    func focusedText() async -> FocusedText?
}

/// What a strategy reports about one attempt.
public enum StrategyResult: Sendable, Equatable {
    /// The text went in. `verified` is true when the target's own text showed it.
    case inserted(verified: Bool)
    /// The text went in as bursts, each verified in the target.
    case streamed
    /// The text did not go in; the chain moves on to the next strategy.
    case failed(reason: String)
    /// Text might already be in the field, or the target moved. Stop without trying another strategy.
    case interrupted(reason: String)
}

/// What a strategy can use while inserting.
public struct InsertionContext: Sendable {
    /// The focused element's text before the attempt; `nil` when the target does not expose it.
    public let before: FocusedText?
    /// Reads the focused element's text again.
    public let readText: @Sendable () async -> FocusedText?
    /// Bundle ID approved for guarded Accessibility streaming, if requested and supported.
    public let streamingTarget: String?
    /// Waits; injected so tests do not spend real time.
    public let sleep: @Sendable (Duration) async -> Void

    public init(
        before: FocusedText?,
        readText: @escaping @Sendable () async -> FocusedText?,
        streamingTarget: String? = nil,
        sleep: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.before = before
        self.readText = readText
        self.streamingTarget = streamingTarget
        self.sleep = sleep
    }

    /// Compares the target's text with `before` until it shows a change or `timeout` passes.
    /// - Returns: `.unverifiable` at once when the target does not expose its text.
    public func verify(
        _ text: String,
        timeout: Duration,
        interval: Duration = .milliseconds(25)
    ) async -> InsertionVerdict {
        guard let before else { return .unverifiable }
        var waited = Duration.zero
        while true {
            let verdict = InsertionVerifier.verdict(inserting: text, before: before, after: await readText())
            if verdict != .unchanged || waited >= timeout { return verdict }
            await sleep(interval)
            waited += interval
        }
    }
}

/// One way of inserting text.
public protocol InsertionStrategy: Sendable {
    var kind: InsertionStrategyKind { get }
    /// Tries to insert `text` into the focused element of the frontmost app.
    func insert(_ text: String, context: InsertionContext) async -> StrategyResult
    /// Called once when the chain is done, for work that depends on how the whole insertion ended.
    /// - Parameter laterStrategyVerified: A strategy tried after this one put the text in and the target showed it.
    func conclude(laterStrategyVerified: Bool) async
}

extension InsertionStrategy {
    public func conclude(laterStrategyVerified: Bool) async {}
}

/// Why nothing was attempted.
public enum InsertionRefusal: Sendable, Equatable {
    /// The focused element is a password field; a transcript is never typed or pasted into one.
    case secureField
    /// Secure keyboard entry is on, so a password field may have focus.
    case secureInputActive
    /// Accessibility permission is missing; no strategy can work without it.
    case accessibilityPermissionMissing
    /// The focused element is a control that does not take text; typing there would trigger shortcuts.
    case noTextInputFocused
    /// There is no text to insert.
    case emptyText
    /// Another app came to the front while a strategy was waiting; the text is not typed into the wrong app.
    case frontmostAppChanged
}

/// One strategy's part in an insertion.
public struct StrategyAttempt: Sendable, Equatable {
    public let kind: InsertionStrategyKind
    public let result: StrategyResult
    /// Set when the strategy was not run, with the rule that excluded it.
    public let skipped: Bool

    public init(kind: InsertionStrategyKind, result: StrategyResult, skipped: Bool = false) {
        self.kind = kind
        self.result = result
        self.skipped = skipped
    }
}

/// How an insertion ended.
public struct InsertionOutcome: Sendable, Equatable {
    public enum Status: Sendable, Equatable {
        case inserted(by: InsertionStrategyKind, verified: Bool)
        case refused(InsertionRefusal)
        /// Every eligible strategy failed.
        case failed
    }

    public let status: Status
    public let target: InsertionTarget
    /// Every strategy of the app's profile in order, including the ones that were skipped.
    public let attempts: [StrategyAttempt]

    public init(status: Status, target: InsertionTarget, attempts: [StrategyAttempt] = []) {
        self.status = status
        self.target = target
        self.attempts = attempts
    }

    public var isInserted: Bool {
        if case .inserted = status { true } else { false }
    }

    /// Why the text is not in the target, for the failed state of the session; `nil` after a successful insertion.
    public var failureReason: String? {
        switch status {
        case .inserted:
            return nil
        case .refused(.secureField):
            return "Not inserted: the focused field is a password field"
        case .refused(.secureInputActive):
            return "Not inserted: secure keyboard entry is on, so a password field may have focus"
        case .refused(.accessibilityPermissionMissing):
            return "Not inserted: Accessibility permission is missing"
        case .refused(.noTextInputFocused):
            return "Not inserted: no text field has focus"
        case .refused(.emptyText):
            return "Nothing to insert"
        case .refused(.frontmostAppChanged):
            return "Not inserted: another app came to the front"
        case .failed:
            if let last = attempts.last, case .interrupted = last.result {
                if last.kind == .pasteboard {
                    return "Press ⌘V in the destination app if the transcript is still on the clipboard."
                        + " Otherwise, copy it from History."
                }
                return "Insertion interrupted. Use Paste Last Transcript."
            }
            return "Not inserted (" + attemptDescriptions(failedOnly: true).joined(separator: "; ") + ")"
        }
    }

    /// One line for the log: the status, the app and what each strategy did. Never contains the text.
    public var logDescription: String {
        let result =
            switch status {
            case .inserted(let kind, let verified):
                "inserted by \(kind.rawValue) (\(verified ? "verified" : "not verified"))"
            case .refused(let refusal): "refused (\(refusal))"
            case .failed: "failed"
            }
        return "\(result) in \(target.bundleIdentifier ?? "unknown app"), focus \(target.focusedRole ?? "unknown") ["
            + attemptDescriptions(failedOnly: false).joined(separator: "; ") + "]"
    }

    private func attemptDescriptions(failedOnly: Bool) -> [String] {
        attempts.compactMap { attempt in
            switch attempt.result {
            case .failed(let reason), .interrupted(let reason):
                "\(attempt.kind.rawValue): \(attempt.skipped ? "skipped, " : "")\(reason)"
            case .inserted(let verified):
                failedOnly ? nil : "\(attempt.kind.rawValue): inserted, \(verified ? "verified" : "not verified")"
            case .streamed:
                failedOnly ? nil : "\(attempt.kind.rawValue): streamed, verified"
            }
        }
    }
}

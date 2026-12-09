// Onboarding.swift
// First-run setup: the steps, when each is satisfied, where to resume and
// when setup counts as finished. The window shows `OnboardingFlow.step` and
// calls `advance`; the decisions are here.

/// The setup steps, in order.
public enum OnboardingStep: String, Sendable, CaseIterable, Comparable {
    case welcome
    case microphone
    case accessibility
    case model
    /// Press the hotkey, then dictate into a text field in the window.
    case tryIt

    public static func < (left: OnboardingStep, right: OnboardingStep) -> Bool {
        left.index < right.index
    }

    var index: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    /// The step after this one, or `nil` for the last.
    public var next: OnboardingStep? {
        index + 1 < Self.allCases.count ? Self.allCases[index + 1] : nil
    }

    /// The step before this one, or `nil` for the first.
    public var previous: OnboardingStep? {
        index > 0 ? Self.allCases[index - 1] : nil
    }

    public var title: String {
        switch self {
        case .welcome: "Welcome to Reecho"
        case .microphone: "Microphone access"
        case .accessibility: "Type in other apps"
        case .model: "Speech model"
        case .tryIt: "Your first dictation"
        }
    }

    public var explanation: String {
        switch self {
        case .welcome:
            "Speak instead of typing. Reecho turns speech into text on this Mac and types it where your cursor is."
        case .microphone: "Reecho uses the microphone for dictation, recordings and input tests."
        case .accessibility:
            "Accessibility lets the shortcut work and puts your words at the cursor in other apps."
        case .model:
            "Download the speech model once. After that, dictation works offline and your audio stays on this Mac."
        case .tryIt: "You can practice again in Quick Guide."
        }
    }
}

/// The short tour shown in Quick Guide after setup.
public enum QuickGuideStep: Int, CaseIterable, Sendable {
    case dictation = 1
    case history
    case studio

    /// The next stop in the tour; the last step has none.
    public var next: Self? { Self(rawValue: rawValue + 1) }

    /// The previous stop in the tour; the first step has none.
    public var previous: Self? { Self(rawValue: rawValue - 1) }
}

/// What the flow looks at to decide whether a step is done.
public struct OnboardingFacts: Sendable, Equatable {
    public var health: HealthFacts
    /// The user pressed the dictation hotkey while on the last step.
    public var hotkeyPressed: Bool
    /// A dictation put text into the practice field.
    public var dictated: Bool

    public init(health: HealthFacts = HealthFacts(), hotkeyPressed: Bool = false, dictated: Bool = false) {
        self.health = health
        self.hotkeyPressed = hotkeyPressed
        self.dictated = dictated
    }
}

/// What is remembered between launches.
public struct OnboardingProgress: Sendable, Equatable {
    /// Setup was finished (or its last step skipped) once. It does not open by itself again.
    public var completed: Bool
    /// The step the user was on when the window was last open.
    public var step: OnboardingStep

    public init(completed: Bool = false, step: OnboardingStep = .welcome) {
        self.completed = completed
        self.step = step
    }

    /// Creating even a temporary active event tap can trigger the system's first Accessibility prompt.
    public func canProbeGlobalKeys(requested: Bool, alreadyTrusted: Bool) -> Bool {
        completed || step > .accessibility || requested || alreadyTrusted
    }

    /// The form kept in user defaults.
    public var storedValue: String { "\(completed ? "done" : "open"):\(step.rawValue)" }

    /// Reads `storedValue`; anything else is a fresh start.
    public init(storedValue: String?) {
        let parts = (storedValue ?? "").split(separator: ":").map(String.init)
        guard parts.count == 2, let step = OnboardingStep(rawValue: parts[1]), ["done", "open"].contains(parts[0])
        else {
            self.init()
            return
        }
        self.init(completed: parts[0] == "done", step: step)
    }
}

/// The primary button of a step.
public enum OnboardingAction: Sendable, Equatable {
    /// Go to the next step.
    case next
    /// Run a fix first (ask for a permission, retry the download).
    case fix(HealthFix)
    /// Nothing to press: the step completes by itself (the download is running).
    case wait
    /// Close the window; setup is complete.
    case finish

    public var title: String {
        switch self {
        case .next: "Continue"
        case .fix(let fix): fix.title
        case .wait: "Downloading…"
        case .finish: "Done"
        }
    }
}

/// Walks the user through setup.
public struct OnboardingFlow: Sendable, Equatable {
    /// Identifies the practice editor, not another text field in the app.
    public static let practiceFieldIdentifier = "onboarding-practice"

    public private(set) var progress: OnboardingProgress

    public init(progress: OnboardingProgress = OnboardingProgress()) {
        self.progress = progress
    }

    /// The step on screen.
    public var step: OnboardingStep { progress.step }

    /// Whether setup opens by itself at launch.
    public var presentsAtLaunch: Bool { !progress.completed }

    /// Whether a recorded dictation was verified in the practice editor on the last step.
    public func acceptsPracticeInsertion(_ outcome: InsertionOutcome, appBundleIdentifier: String) -> Bool {
        guard case .inserted(_, verified: true) = outcome.status else { return false }
        return step == .tryIt && outcome.target.bundleIdentifier == appBundleIdentifier
            && outcome.target.focusedIdentifier == Self.practiceFieldIdentifier
    }

    /// Whether what `step` asks for is in place.
    public static func isSatisfied(_ step: OnboardingStep, facts: OnboardingFacts) -> Bool {
        switch step {
        case .welcome: true
        case .microphone: facts.health.microphone == .granted
        case .accessibility: facts.health.hotkey == .granted
        case .model: facts.health.engine == .ready
        case .tryIt: facts.dictated
        }
    }

    /// What the step still needs, as a health issue with its fix; `nil` when it needs nothing or
    /// only patience.
    public static func blocker(of step: OnboardingStep, facts: OnboardingFacts) -> HealthIssue? {
        let issues = HealthReport.issues(for: facts.health)
        return issues.first { issue in
            switch (step, issue) {
            case (.microphone, .microphoneDenied), (.microphone, .microphoneNotDecided),
                (.accessibility, .accessibilityMissing), (.accessibility, .accessibilityLimited),
                (.model, .modelUnavailable), (.tryIt, .microphoneMissing):
                true
            default: false
            }
        }
    }

    /// The primary button for the step on screen.
    public func action(facts: OnboardingFacts) -> OnboardingAction {
        if Self.isSatisfied(step, facts: facts) { return step.next == nil ? .finish : .next }
        if let fix = Self.blocker(of: step, facts: facts)?.fix, step != .tryIt {
            if fix == .openAccessibilitySettings && !progress.completed { return .fix(.requestAccessibility) }
            return .fix(fix)
        }
        return .wait
    }

    /// Where to open the window: the remembered step, pulled back to the earliest step before it
    /// that is no longer satisfied (a permission taken away since). A finished setup opened again
    /// from the menu starts at the first step that needs attention, or at the hotkey test.
    public mutating func resume(facts: OnboardingFacts) {
        let limit = progress.completed ? OnboardingStep.tryIt : progress.step
        let unsatisfied = OnboardingStep.allCases.first { $0 < limit && !Self.isSatisfied($0, facts: facts) }
        progress.step = unsatisfied ?? limit
    }

    /// Moves on when the step is satisfied; on the last step, completes setup.
    /// - Returns: `true` when the window should close.
    @discardableResult
    public mutating func advance(facts: OnboardingFacts) -> Bool {
        guard Self.isSatisfied(step, facts: facts) else { return false }
        guard let next = step.next else {
            progress.completed = true
            return true
        }
        progress.step = next
        return false
    }

    /// Goes back one step.
    public mutating func back() {
        if let previous = step.previous { progress.step = previous }
    }

    /// Ends setup from the last step without a dictation, for a Mac that has no microphone yet.
    /// Earlier steps cannot be skipped: without them dictation cannot work at all.
    /// - Returns: `true` when setup was completed.
    @discardableResult
    public mutating func skipTest() -> Bool {
        guard step == .tryIt else { return false }
        progress.completed = true
        return true
    }

    /// What the last step tells the user to do now.
    /// - Parameter mode: Decides the wording: a held key is let go, a toggle key is pressed again.
    public static func tryItPrompt(facts: OnboardingFacts, hotkey: String, mode: HotkeyMode = .pushToTalk) -> String {
        if facts.dictated { return "Reecho is ready in the menu bar." }
        if !facts.health.hasMicrophone { return "Connect a microphone to try dictation." }
        switch mode {
        case .pushToTalk: return "Hold \(hotkey), speak, then release."
        case .toggle: return "Press \(hotkey), speak, then press it again."
        }
    }
}

// InsertionChain.swift
// Runs the strategies of the target app's profile in order until one puts the
// text in. Refuses secure fields and missing permission before any strategy
// runs, and checks the target again before each attempt because focus can
// move while a strategy is waiting: a fallback never goes to another app or
// into a password field.

/// Inserts text into the frontmost app.
public struct InsertionChain: Sendable {
    private let inspector: any InsertionTargetInspecting
    private let strategies: [any InsertionStrategy]
    private let profiles: InsertionProfiles
    private let streamingEnabled: @Sendable () async -> Bool
    private let sleep: @Sendable (Duration) async -> Void

    /// - Parameters:
    ///   - strategies: The available implementations; a kind without one is skipped.
    ///   - sleep: Waits; injected so tests do not spend real time.
    public init(
        inspector: any InsertionTargetInspecting,
        strategies: [any InsertionStrategy],
        profiles: InsertionProfiles = .measured,
        streamingEnabled: @escaping @Sendable () async -> Bool = { false },
        sleep: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.inspector = inspector
        self.strategies = strategies
        self.profiles = profiles
        self.streamingEnabled = streamingEnabled
        self.sleep = sleep
    }

    /// Why nothing may be inserted into `target`, or `nil` when insertion may go ahead.
    public static func refusal(for target: InsertionTarget) -> InsertionRefusal? {
        if target.isSecureField { return .secureField }
        if target.isSecureInputActive { return .secureInputActive }
        if !target.isAccessibilityTrusted { return .accessibilityPermissionMissing }
        if target.focus == .notTextInput { return .noTextInputFocused }
        return nil
    }

    /// Inserts `text` at the focus of the frontmost app.
    /// - Parameter forcing: Restricts the chain to one strategy (used by the insertion matrix).
    public func insert(_ text: String, forcing: InsertionStrategyKind? = nil) async -> InsertionOutcome {
        let prefersStreaming = await streamingEnabled()
        var target = await inspector.currentTarget()
        guard !text.isEmpty else { return InsertionOutcome(status: .refused(.emptyText), target: target) }
        if let refusal = Self.refusal(for: target) {
            return InsertionOutcome(status: .refused(refusal), target: target)
        }

        var attempts: [StrategyAttempt] = []
        var tried: [any InsertionStrategy] = []
        var status = InsertionOutcome.Status.failed
        let profile = profiles.profile(for: target.bundleIdentifier)

        for planned in profiles.plan(for: target.bundleIdentifier, text: text, forcing: forcing) {
            if let exclusion = planned.exclusion {
                attempts.append(StrategyAttempt(kind: planned.kind, result: .failed(reason: exclusion), skipped: true))
                continue
            }
            guard let strategy = strategies.first(where: { $0.kind == planned.kind }) else {
                attempts.append(
                    StrategyAttempt(kind: planned.kind, result: .failed(reason: "not available"), skipped: true)
                )
                continue
            }
            if !tried.isEmpty {
                let original = target.bundleIdentifier
                target = await inspector.currentTarget()
                if target.bundleIdentifier != original {
                    status = .refused(.frontmostAppChanged)
                    break
                }
            }
            if let refusal = Self.refusal(for: target) {
                status = .refused(refusal)
                break
            }
            let context = InsertionContext(
                before: await inspector.focusedText(),
                readText: { [inspector] in await inspector.focusedText() },
                streamingTarget: prefersStreaming && profile.streamsAccessibility && planned.kind == .accessibility
                    ? target.bundleIdentifier : nil,
                sleep: sleep
            )
            tried.append(strategy)
            let result = await strategy.insert(text, context: context)
            attempts.append(StrategyAttempt(kind: planned.kind, result: result))
            if case .inserted(let verified) = result {
                status = .inserted(by: planned.kind, verified: verified)
                break
            }
            if case .streamed = result {
                status = .inserted(by: planned.kind, verified: true)
                break
            }
            if case .interrupted = result { break }
        }

        let last = tried.count - 1
        for (index, strategy) in tried.enumerated() {
            let laterVerified = index < last && status == .inserted(by: tried[last].kind, verified: true)
            await strategy.conclude(laterStrategyVerified: laterVerified)
        }
        return InsertionOutcome(status: status, target: target, attempts: attempts)
    }
}

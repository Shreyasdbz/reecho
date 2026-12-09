// PasteboardStrategy.swift
// Inserts by pasting, and owns the rules for giving the pasteboard back.
//
// The failure this avoids: restoring the previous pasteboard on a timer, before
// the target app has read it, pastes the old contents instead of the
// transcript. Here the previous contents are restored only on evidence that
// the paste keystroke was handled: the transcript was read from the pasteboard
// and the target's text is not exposed, the target's own text changed, or a strategy tried
// later was verified (key events are handled in order, so the paste keystroke
// is behind us). Without evidence the transcript stays on the pasteboard.
// The previous contents are never written over something another app or the
// user put on the pasteboard in the meantime.

/// The system pasteboard and the paste keystroke. Implemented in the app target.
public protocol PasteboardDriving: Sendable {
    /// Saves the current contents and puts `text` on the pasteboard so that a read of it can be observed.
    /// - Returns: The pasteboard's change count after the write, or `nil` when the write failed
    ///   (the pasteboard is then as it was).
    func stage(_ text: String) async -> Int?
    /// The pasteboard's current change count; it differs from the staged one once anyone else writes.
    func changeCount() async -> Int
    /// Whether the staged text has been read from the pasteboard.
    func stagedTextWasRead() async -> Bool
    /// Sends the paste keystroke to the frontmost app.
    /// - Returns: `false` when the keystroke could not be posted.
    func sendPasteKeystroke() async -> Bool
    /// Puts the saved contents back and forgets them.
    func restoreSavedContents() async
    /// Forgets the saved contents and leaves `text` on the pasteboard as ordinary text.
    func keepOnPasteboard(_ text: String) async
    /// Forgets the saved contents without touching the pasteboard.
    func discardSavedContents() async
}

public actor PasteboardStrategy: InsertionStrategy {
    public nonisolated let kind = InsertionStrategyKind.pasteboard

    private let driver: any PasteboardDriving
    private let consumptionTimeout: Duration
    private let verificationGrace: Duration
    private let settleDelay: Duration
    private let pollInterval: Duration
    private var pending: (text: String, changeCount: Int, wasRead: Bool)?

    /// - Parameters:
    ///   - consumptionTimeout: How long to wait for evidence that the paste was consumed before the attempt fails.
    ///   - verificationGrace: After the pasteboard was read, how long to wait for the target's text to show it.
    ///   - settleDelay: Pause between the evidence and the restore, for a target that reads more than once.
    public init(
        driver: any PasteboardDriving,
        consumptionTimeout: Duration = .milliseconds(1500),
        verificationGrace: Duration = .milliseconds(400),
        settleDelay: Duration = .milliseconds(120),
        pollInterval: Duration = .milliseconds(20)
    ) {
        self.driver = driver
        self.consumptionTimeout = consumptionTimeout
        self.verificationGrace = verificationGrace
        self.settleDelay = settleDelay
        self.pollInterval = pollInterval
    }

    public func insert(_ text: String, context: InsertionContext) async -> StrategyResult {
        guard let staged = await driver.stage(text) else {
            return .failed(reason: "the pasteboard could not be written")
        }
        guard await driver.sendPasteKeystroke() else {
            // Nothing was sent, so no paste can still arrive: giving the pasteboard back is safe.
            await restoreIfUntouched(since: staged)
            return .failed(reason: "the paste keystroke could not be posted")
        }

        var waited = Duration.zero
        var readAt: Duration?
        while true {
            let verdict = InsertionVerifier.verdict(
                inserting: text,
                before: context.before,
                after: context.before == nil ? nil : await context.readText()
            )
            if verdict == .confirmed || verdict == .changed {
                return await finish(staged: staged, verified: true, context: context)
            }
            if readAt == nil, await driver.stagedTextWasRead() { readAt = waited }
            if readAt != nil, verdict == .unverifiable {
                return await finish(staged: staged, verified: false, context: context)
            }
            if await driver.changeCount() != staged {
                await driver.discardSavedContents()
                return .failed(reason: "another app changed the pasteboard before the paste was consumed")
            }
            if let readAt, waited - readAt >= verificationGrace {
                pending = (text, staged, true)
                return .interrupted(reason: "the pasteboard was read but the target's text did not change")
            }
            if readAt == nil, waited >= consumptionTimeout { break }
            await context.sleep(pollInterval)
            waited += pollInterval
        }
        pending = (text, staged, false)
        return .failed(reason: "the paste was not consumed")
    }

    public func conclude(laterStrategyVerified: Bool) async {
        guard let pending else { return }
        self.pending = nil
        guard await driver.changeCount() == pending.changeCount else {
            await driver.discardSavedContents()
            return
        }
        // A read that came after the attempt gave up is still evidence that the paste was handled.
        let lateRead = !pending.wasRead ? await driver.stagedTextWasRead() : false
        if laterStrategyVerified || lateRead {
            await driver.restoreSavedContents()
        } else {
            await driver.keepOnPasteboard(pending.text)
        }
    }

    private func finish(staged: Int, verified: Bool, context: InsertionContext) async -> StrategyResult {
        await context.sleep(settleDelay)
        await restoreIfUntouched(since: staged)
        return .inserted(verified: verified)
    }

    private func restoreIfUntouched(since staged: Int) async {
        if await driver.changeCount() == staged {
            await driver.restoreSavedContents()
        } else {
            await driver.discardSavedContents()
        }
    }
}

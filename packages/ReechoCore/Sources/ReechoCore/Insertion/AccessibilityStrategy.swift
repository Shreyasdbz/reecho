// AccessibilityStrategy.swift
// Inserts by setting the selected text of the focused element. Many apps
// accept the call and do nothing, so the attempt only counts when the
// element's text shows the change.

/// Writes to the focused element. Implemented in the app target with the Accessibility API.
public protocol FocusedElementWriting: Sendable {
    /// Replaces the selection of the focused element (or inserts at its caret).
    /// - Returns: `false` when the element refused or has no settable selection.
    func replaceSelection(with text: String) async -> Bool
    /// Pins the validated editor for a short series of writes, if the editor supports it.
    func streamingSelection(in bundleIdentifier: String, matching initial: FocusedText) async -> StreamingSelection?
}

extension FocusedElementWriting {
    public func streamingSelection(in bundleIdentifier: String, matching initial: FocusedText) async
        -> StreamingSelection?
    {
        nil
    }
}

public struct AccessibilityStrategy: InsertionStrategy {
    public let kind = InsertionStrategyKind.accessibility
    private let writer: any FocusedElementWriting
    private let verificationTimeout: Duration

    public init(writer: any FocusedElementWriting, verificationTimeout: Duration = .milliseconds(300)) {
        self.writer = writer
        self.verificationTimeout = verificationTimeout
    }

    public func insert(_ text: String, context: InsertionContext) async -> StrategyResult {
        guard let before = context.before else {
            return .failed(reason: "the target does not expose its text, so the result could not be checked")
        }
        if let bundle = context.streamingTarget, let selection = before.selection,
            before.value.utf16.count <= 65_536, (0...before.value.utf16.count).contains(selection.upperBound),
            selection.lowerBound >= 0, let bursts = InsertionBursts.plan(for: text),
            let write = await writer.streamingSelection(in: bundle, matching: before),
            let result = await InsertionBursts.write(bursts, using: write, context: context, before: before)
        {
            return result
        }
        guard await writer.replaceSelection(with: text) else {
            return .failed(reason: "the focused element did not accept the text")
        }
        switch await context.verify(text, timeout: verificationTimeout) {
        case .confirmed, .changed:
            return .inserted(verified: true)
        case .unchanged, .unverifiable:
            return .failed(reason: "the element accepted the text but its content did not change")
        }
    }
}

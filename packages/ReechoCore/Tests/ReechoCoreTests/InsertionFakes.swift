// InsertionFakes.swift
// Scripted stand-ins for the system side of insertion (the focused element,
// the pasteboard, key events), so the decision logic runs without a real app.

@testable import ReechoCore

/// A text field: the strategies' fakes write into it and the chain reads it back.
actor FakeField: InsertionTargetInspecting {
    var target: InsertionTarget
    /// `nil` when the app does not expose its text.
    var text: FocusedText?
    /// Targets returned by successive `currentTarget()` calls after the first; the last one repeats.
    var laterTargets: [InsertionTarget] = []
    private var reads = 0

    init(target: InsertionTarget = InsertionTarget(bundleIdentifier: "test.app"), text: FocusedText? = nil) {
        self.target = target
        self.text = text
    }

    func currentTarget() -> InsertionTarget {
        reads += 1
        if reads > 1, !laterTargets.isEmpty {
            return laterTargets[min(reads - 2, laterTargets.count - 1)]
        }
        return target
    }

    func focusedText() -> FocusedText? { text }

    func setLaterTargets(_ targets: [InsertionTarget]) { laterTargets = targets }

    /// Types at the caret (the end when the selection is unknown).
    func type(_ string: String) {
        guard let current = text else { return }
        let value = InsertionVerifier.expectedValue(inserting: string, into: current) ?? current.value + string
        let caret = (current.selection?.lowerBound ?? current.value.utf16.count) + string.utf16.count
        text = FocusedText(value: value, selection: caret..<caret)
    }
}

struct FakeWriter: FocusedElementWriting {
    var field: FakeField
    var accepts = true
    /// Accepts the call but changes nothing, as many apps do.
    var ignores = false

    func replaceSelection(with text: String) async -> Bool {
        guard accepts else { return false }
        if !ignores { await field.type(text) }
        return true
    }
}

actor FakePoster: KeyEventPosting {
    private let field: FakeField?
    private let failsAt: Int?
    private(set) var strokes: [KeyStroke] = []

    init(field: FakeField? = nil, failsAt: Int? = nil) {
        self.field = field
        self.failsAt = failsAt
    }

    func post(_ stroke: KeyStroke) async -> Bool {
        if strokes.count == failsAt { return false }
        strokes.append(stroke)
        switch stroke {
        case .text(let text): await field?.type(text)
        case .lineBreak: await field?.type("\n")
        }
        return true
    }
}

/// A pasteboard holding one string, with the bookkeeping of the real bridge.
actor FakePasteboard: PasteboardDriving {
    private(set) var contents: String
    private(set) var count = 1
    private(set) var saved: String?
    private(set) var wasRead = false
    private(set) var events: [String] = []
    private(set) var polls = 0

    private let field: FakeField?
    private var canStage = true
    private var canSendKeystroke = true
    /// The number of `changeCount()` polls after which the target reads the pasteboard; `nil` never.
    private var readsAfterPolls: Int?
    private var pastesIntoField = true
    /// The number of polls after which another app writes the pasteboard.
    private var foreignWriteAfterPolls: Int?

    init(contents: String = "previous", field: FakeField? = nil, readsAfterPolls: Int? = 0) {
        self.contents = contents
        self.field = field
        self.readsAfterPolls = readsAfterPolls
    }

    func configure(
        canStage: Bool = true,
        canSendKeystroke: Bool = true,
        pastesIntoField: Bool = true,
        foreignWriteAfterPolls: Int? = nil
    ) {
        self.canStage = canStage
        self.canSendKeystroke = canSendKeystroke
        self.pastesIntoField = pastesIntoField
        self.foreignWriteAfterPolls = foreignWriteAfterPolls
    }

    /// Another app or the user copies something.
    func foreignWrite(_ text: String) {
        contents = text
        count += 1
    }

    /// The target reads the pasteboard late, after the strategy stopped waiting.
    func readLate() { wasRead = true }

    func stage(_ text: String) -> Int? {
        guard canStage else { return nil }
        saved = contents
        contents = text
        count += 1
        wasRead = false
        events.append("stage")
        return count
    }

    func changeCount() async -> Int {
        polls += 1
        if let foreignWriteAfterPolls, polls > foreignWriteAfterPolls {
            self.foreignWriteAfterPolls = nil
            foreignWrite("copied by someone else")
        }
        return count
    }

    func stagedTextWasRead() async -> Bool {
        if !wasRead, let readsAfterPolls, polls >= readsAfterPolls, events.contains("paste") {
            wasRead = true
            if pastesIntoField { await field?.type(contents) }
        }
        return wasRead
    }

    func sendPasteKeystroke() -> Bool {
        guard canSendKeystroke else { return false }
        events.append("paste")
        return true
    }

    func restoreSavedContents() {
        if let saved {
            contents = saved
            count += 1
        }
        saved = nil
        events.append("restore")
    }

    func keepOnPasteboard(_ text: String) {
        contents = text
        count += 1
        saved = nil
        events.append("keep")
    }

    func discardSavedContents() {
        saved = nil
        events.append("discard")
    }
}

/// A strategy with a fixed result that records how the chain used it.
actor ScriptedStrategy: InsertionStrategy {
    nonisolated let kind: InsertionStrategyKind
    private let result: StrategyResult
    private(set) var inserted: [String] = []
    private(set) var conclusions: [Bool] = []

    init(_ kind: InsertionStrategyKind, _ result: StrategyResult) {
        self.kind = kind
        self.result = result
    }

    func insert(_ text: String, context: InsertionContext) -> StrategyResult {
        inserted.append(text)
        return result
    }

    func conclude(laterStrategyVerified: Bool) {
        conclusions.append(laterStrategyVerified)
    }
}

let noSleep: @Sendable (Duration) async -> Void = { _ in }

func context(for field: FakeField) async -> InsertionContext {
    InsertionContext(before: await field.focusedText(), readText: { await field.focusedText() }, sleep: noSleep)
}

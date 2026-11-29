// Exercises burst boundaries, eligibility, and the stop that prevents duplicating a partial write.

import Testing

@testable import ReechoCore

private actor BurstWriter: FocusedElementWriting {
    let field: FakeField
    let stopAt: Int?
    let stopWith: StreamingWrite
    private(set) var bursts: [String] = []
    private(set) var wholeWrites: [String] = []

    init(field: FakeField, stopAt: Int? = nil, stopWith: StreamingWrite = .interrupted) {
        self.field = field
        self.stopAt = stopAt
        self.stopWith = stopWith
    }

    func streamingSelection(in bundleIdentifier: String, matching initial: FocusedText) async -> StreamingSelection? {
        { text, before, after in await self.write(text, before: before, after: after) }
    }

    func replaceSelection(with text: String) async -> Bool {
        wholeWrites.append(text)
        await field.type(text)
        return true
    }

    private func write(_ text: String, before: FocusedText, after: FocusedText) async -> StreamingWrite {
        if bursts.count == stopAt { return stopWith }
        #expect(await field.focusedText() == before)
        bursts.append(text)
        await field.type(text)
        #expect(await field.focusedText() == after)
        return .written
    }
}

@Suite struct InsertionBurstsTests {
    let text = "Zoë met  👩🏽‍💻 at the café."

    @Test func plansConsecutiveWordBurstsAndKeepsWhitespace() throws {
        let bursts = try #require(InsertionBursts.plan(for: text))
        #expect(bursts.count == 3)
        #expect(bursts.joined() == text)
        #expect(bursts.dropLast().allSatisfy { $0.last?.isWhitespace == true })
        #expect(InsertionBursts.plan(for: "Three words here") == nil)
        #expect(InsertionBursts.plan(for: "Four words\nare here") == nil)
        #expect(InsertionBursts.plan(for: String(repeating: "word ", count: 900)) == nil)
    }

    @Test(arguments: [false, true], ["com.apple.TextEdit", "com.apple.Notes", "unknown.editor"])
    func usesBurstsOnlyWhenEnabledInAMeasuredEditor(enabled: Bool, bundle: String) async {
        let field = field(bundle: bundle)
        let writer = BurstWriter(field: field)
        let chain = InsertionChain(
            inspector: field, strategies: [AccessibilityStrategy(writer: writer)],
            streamingEnabled: { enabled }, sleep: noSleep
        )
        let result = await chain.insert(text)
        #expect(result.status == .inserted(by: .accessibility, verified: true))
        #expect(await field.focusedText()?.value == "Prefix \(text) suffix")
        if enabled && bundle == "com.apple.TextEdit" {
            #expect(await writer.bursts.count == 3)
            #expect(await writer.wholeWrites.isEmpty)
        } else {
            #expect(await writer.bursts.isEmpty)
            #expect(await writer.wholeWrites == [text])
        }
    }

    @Test func partialWritePreventsAnotherStrategy() async {
        let field = field()
        let writer = BurstWriter(field: field, stopAt: 1)
        let paste = ScriptedStrategy(.pasteboard, .inserted(verified: true))
        let chain = InsertionChain(
            inspector: field, strategies: [AccessibilityStrategy(writer: writer), paste],
            streamingEnabled: { true }, sleep: noSleep
        )
        let outcome = await chain.insert(text)
        #expect(outcome.status == .failed)
        #expect(outcome.failureReason == "Insertion interrupted. Use Paste Last Transcript.")
        #expect(await writer.bursts.count == 1)
        #expect(await writer.wholeWrites.isEmpty)
        #expect(await paste.inserted.isEmpty)
    }

    @Test func fallsBackToSingleWriteWhenTheFirstBurstDefinitelyDidNotWrite() async {
        let field = field()
        let writer = BurstWriter(field: field, stopAt: 0, stopWith: .unwritten)
        let result = await AccessibilityStrategy(writer: writer).insert(
            text,
            context: InsertionContext(
                before: await field.focusedText(), readText: { await field.focusedText() },
                streamingTarget: "com.apple.TextEdit", sleep: noSleep)
        )
        #expect(result == .inserted(verified: true))
        #expect(await writer.bursts.isEmpty)
        #expect(await writer.wholeWrites == [text])
    }

    private func field(bundle: String = "com.apple.TextEdit") -> FakeField {
        FakeField(
            target: InsertionTarget(bundleIdentifier: bundle),
            text: FocusedText(value: "Prefix replace suffix", selection: 7..<14)
        )
    }
}

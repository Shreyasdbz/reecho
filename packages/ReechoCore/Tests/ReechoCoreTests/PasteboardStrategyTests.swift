import Testing

@testable import ReechoCore

/// The restore rules: the previous pasteboard comes back only on evidence that the paste was consumed.
@Suite struct PasteboardStrategyTests {
    private func strategy(_ pasteboard: FakePasteboard) -> PasteboardStrategy {
        PasteboardStrategy(
            driver: pasteboard,
            consumptionTimeout: .milliseconds(100),
            verificationGrace: .milliseconds(40),
            settleDelay: .milliseconds(10),
            pollInterval: .milliseconds(20)
        )
    }

    @Test func restoresAfterTheTargetShowsTheText() async {
        let field = FakeField(text: FocusedText(value: "", selection: 0..<0))
        let pasteboard = FakePasteboard(field: field, readsAfterPolls: 2)
        let result = await strategy(pasteboard).insert("hello", context: context(for: field))
        #expect(result == .inserted(verified: true))
        #expect(await pasteboard.contents == "previous")
        #expect(await pasteboard.events == ["stage", "paste", "restore"])
        #expect(await field.focusedText()?.value == "hello")
    }

    @Test func doesNotRestoreBeforeThePasteIsConsumed() async {
        let field = FakeField(text: FocusedText(value: "", selection: 0..<0))
        let pasteboard = FakePasteboard(field: field, readsAfterPolls: 3)
        let sleeps = Counter()
        let context = InsertionContext(
            before: await field.focusedText(),
            readText: { await field.focusedText() },
            sleep: { _ in
                // While the strategy waits, the transcript must still be what a paste would read.
                if await !pasteboard.wasRead { #expect(await pasteboard.contents == "hello") }
                await sleeps.increment()
            }
        )
        #expect(await strategy(pasteboard).insert("hello", context: context) == .inserted(verified: true))
        #expect(await sleeps.value >= 3)
        #expect(await pasteboard.contents == "previous")
    }

    @Test func aReadIsEvidenceWhenTheTextIsNotExposed() async {
        let field = FakeField(text: nil)
        let pasteboard = FakePasteboard(field: field, readsAfterPolls: 1)
        let result = await strategy(pasteboard).insert("hello", context: context(for: field))
        #expect(result == .inserted(verified: false))
        #expect(await pasteboard.contents == "previous")
    }

    @Test func aReadWithoutAVisibleChangeKeepsTheTranscriptAfterTheGrace() async {
        // The target read the pasteboard but its exposed text never showed the paste.
        let field = FakeField(text: FocusedText(value: ""))
        let pasteboard = FakePasteboard(field: field)
        await pasteboard.configure(pastesIntoField: false)
        let strategy = strategy(pasteboard)
        let result = await strategy.insert("hello", context: context(for: field))
        #expect(result == .interrupted(reason: "the pasteboard was read but the target's text did not change"))
        await strategy.conclude(laterStrategyVerified: false)
        #expect(await pasteboard.contents == "hello")
        #expect(await pasteboard.events.last == "keep")
    }

    @Test func aReadWithoutAVisibleChangeDoesNotTypeIntoTerminal() async {
        let field = FakeField(
            target: InsertionTarget(bundleIdentifier: "com.apple.Terminal"),
            text: FocusedText(value: "Prompt: "))
        let pasteboard = FakePasteboard(field: field)
        await pasteboard.configure(pastesIntoField: false)
        let poster = FakePoster(field: field)
        let chain = InsertionChain(
            inspector: field, strategies: [strategy(pasteboard), KeyEventStrategy(poster: poster)], sleep: noSleep)

        let outcome = await chain.insert("hello")

        #expect(outcome.status == .failed)
        #expect(
            outcome.failureReason
                == "Press ⌘V in the destination app if the transcript is still on the clipboard."
                + " Otherwise, copy it from History.")
        #expect(outcome.attempts.map(\.kind) == [.pasteboard])
        #expect(await poster.strokes.isEmpty)
        #expect(await pasteboard.contents == "hello")
        #expect(await pasteboard.events.last == "keep")
    }

    @Test func keepsTheTranscriptWhenThePasteIsNeverConsumed() async {
        let field = FakeField(text: FocusedText(value: ""))
        let pasteboard = FakePasteboard(field: field, readsAfterPolls: nil)
        let strategy = strategy(pasteboard)
        let result = await strategy.insert("hello", context: context(for: field))
        #expect(result == .failed(reason: "the paste was not consumed"))
        // Not restored on the timeout: a late paste must still get the transcript.
        #expect(await pasteboard.contents == "hello")
        #expect(await pasteboard.events == ["stage", "paste"])

        await strategy.conclude(laterStrategyVerified: false)
        #expect(await pasteboard.contents == "hello")
        #expect(await pasteboard.events.last == "keep")
        #expect(await pasteboard.saved == nil)
    }

    @Test func restoresOnceALaterStrategyIsVerified() async {
        let pasteboard = FakePasteboard(readsAfterPolls: nil)
        let strategy = strategy(pasteboard)
        _ = await strategy.insert("hello", context: InsertionContext(before: nil, readText: { nil }, sleep: noSleep))
        await strategy.conclude(laterStrategyVerified: true)
        #expect(await pasteboard.contents == "previous")
    }

    @Test func restoresWhenThePasteWasReadAfterTheTimeout() async {
        let pasteboard = FakePasteboard(readsAfterPolls: nil)
        let strategy = strategy(pasteboard)
        _ = await strategy.insert("hello", context: InsertionContext(before: nil, readText: { nil }, sleep: noSleep))
        await pasteboard.readLate()
        await strategy.conclude(laterStrategyVerified: false)
        #expect(await pasteboard.contents == "previous")
    }

    @Test func neverOverwritesWhatAnotherAppCopiedWhileWaiting() async {
        let pasteboard = FakePasteboard(readsAfterPolls: nil)
        await pasteboard.configure(foreignWriteAfterPolls: 2)
        let result = await strategy(pasteboard).insert(
            "hello", context: InsertionContext(before: nil, readText: { nil }, sleep: noSleep))
        #expect(result == .failed(reason: "another app changed the pasteboard before the paste was consumed"))
        #expect(await pasteboard.contents == "copied by someone else")
        #expect(await pasteboard.events.last == "discard")
    }

    @Test func neverOverwritesWhatAnotherAppCopiedAfterThePaste() async {
        // The copy lands between the evidence and the restore.
        let field = FakeField(text: nil)
        let pasteboard = FakePasteboard(field: field)
        let context = InsertionContext(
            before: nil, readText: { nil }, sleep: { _ in await pasteboard.foreignWrite("newer") })
        #expect(await strategy(pasteboard).insert("hello", context: context) == .inserted(verified: false))
        #expect(await pasteboard.contents == "newer")
        #expect(await pasteboard.events.last == "discard")
    }

    @Test func neverOverwritesWhatAnotherAppCopiedBeforeTheChainEnds() async {
        let pasteboard = FakePasteboard(readsAfterPolls: nil)
        let strategy = strategy(pasteboard)
        _ = await strategy.insert("hello", context: InsertionContext(before: nil, readText: { nil }, sleep: noSleep))
        await pasteboard.foreignWrite("newer")
        await strategy.conclude(laterStrategyVerified: true)
        #expect(await pasteboard.contents == "newer")
        #expect(await pasteboard.events.last == "discard")
    }

    @Test func givesThePasteboardBackWhenTheKeystrokeCannotBeSent() async {
        let pasteboard = FakePasteboard()
        await pasteboard.configure(canSendKeystroke: false)
        let strategy = strategy(pasteboard)
        let result = await strategy.insert(
            "hello", context: InsertionContext(before: nil, readText: { nil }, sleep: noSleep))
        #expect(result == .failed(reason: "the paste keystroke could not be posted"))
        #expect(await pasteboard.contents == "previous")
        await strategy.conclude(laterStrategyVerified: false)
        #expect(await pasteboard.events == ["stage", "restore"])
    }

    @Test func failsWhenThePasteboardCannotBeWritten() async {
        let pasteboard = FakePasteboard()
        await pasteboard.configure(canStage: false)
        let result = await strategy(pasteboard).insert(
            "hello", context: InsertionContext(before: nil, readText: { nil }, sleep: noSleep))
        #expect(result == .failed(reason: "the pasteboard could not be written"))
        #expect(await pasteboard.contents == "previous")
        #expect(await pasteboard.events.isEmpty)
    }
}

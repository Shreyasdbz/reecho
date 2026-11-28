import Testing

@testable import ReechoCore

@Suite struct InsertionVerifierTests {
    private func verdict(_ text: String, _ before: FocusedText?, _ after: FocusedText?) -> InsertionVerdict {
        InsertionVerifier.verdict(inserting: text, before: before, after: after)
    }

    @Test func textThatIsNotExposedCannotBeVerified() {
        #expect(verdict("hi", nil, FocusedText(value: "hi")) == .unverifiable)
        #expect(verdict("hi", FocusedText(value: ""), nil) == .unverifiable)
    }

    @Test func unchangedTextMeansNothingWasInserted() {
        #expect(verdict("hi", FocusedText(value: "abc"), FocusedText(value: "abc")) == .unchanged)
        // A line-ending difference alone is not a change.
        #expect(verdict("hi", FocusedText(value: "a\r\nb"), FocusedText(value: "a\nb")) == .unchanged)
    }

    @Test func replacingTheSelectionIsConfirmed() {
        let before = FocusedText(value: "say WORD now", selection: 4..<8)
        #expect(verdict("hello", before, FocusedText(value: "say hello now")) == .confirmed)
    }

    @Test func replacingTheSelectionWithTheSameTextIsConfirmedByTheCaret() {
        let before = FocusedText(value: "say hello now", selection: 4..<9)
        #expect(verdict("hello", before, FocusedText(value: "say hello now", selection: 9..<9)) == .confirmed)
        // The selection is still there, or is not reported: nothing shows that the text went in.
        #expect(verdict("hello", before, before) == .unchanged)
        #expect(verdict("hello", before, FocusedText(value: "say hello now")) == .unchanged)
        // Other text with the same value and a moved caret is not an insertion.
        #expect(verdict("howdy", before, FocusedText(value: "say hello now", selection: 9..<9)) == .unchanged)
    }

    @Test func selectionOffsetsAreUTF16() {
        // The emoji takes two UTF-16 units, so the caret after it is at offset 2.
        let before = FocusedText(value: "🎉", selection: 2..<2)
        #expect(InsertionVerifier.expectedValue(inserting: "é", into: before) == "🎉é")
        #expect(verdict("é", before, FocusedText(value: "🎉é")) == .confirmed)
    }

    @Test func aSelectionOutsideTheTextIsIgnored() {
        #expect(
            InsertionVerifier.expectedValue(inserting: "x", into: FocusedText(value: "ab", selection: 1..<9)) == nil)
        #expect(
            InsertionVerifier.expectedValue(inserting: "x", into: FocusedText(value: "ab", selection: -1..<1)) == nil)
        #expect(InsertionVerifier.expectedValue(inserting: "x", into: FocusedText(value: "ab")) == nil)
    }

    @Test func aNewOccurrenceIsConfirmedWithoutASelection() {
        #expect(verdict("hi", FocusedText(value: "hi there"), FocusedText(value: "hi there hi")) == .confirmed)
    }

    @Test func lineEndingsOfTheTargetDoNotMatter() {
        let after = FocusedText(value: "one\rtwo\u{2028}three\r\nfour")
        #expect(verdict("one\ntwo\nthree\nfour", FocusedText(value: "", selection: 0..<0), after) == .confirmed)
    }

    @Test func textTheAppRewroteCountsAsChanged() {
        // Smart quotes: the app put in something other than what was sent.
        #expect(verdict("it's", FocusedText(value: ""), FocusedText(value: "it’s")) == .changed)
    }

    @Test func occurrencesDoNotOverlap() {
        #expect(InsertionVerifier.occurrences(of: "aa", in: "aaaa") == 2)
        #expect(InsertionVerifier.occurrences(of: "", in: "abc") == 0)
        #expect(InsertionVerifier.occurrences(of: "abcd", in: "abc") == 0)
        #expect(InsertionVerifier.occurrences(of: "ab", in: "xaab") == 1)
    }

    @Test func contextWaitsForTheTextToChange() async {
        let field = FakeField(text: FocusedText(value: ""))
        let before = await field.focusedText()
        let sleeps = Counter()
        let context = InsertionContext(
            before: before,
            readText: { await field.focusedText() },
            sleep: { _ in
                if await sleeps.increment() == 3 { await field.type("hello") }
            }
        )
        #expect(await context.verify("hello", timeout: .seconds(1)) == .confirmed)
        #expect(await sleeps.value == 3)
    }

    @Test func contextGivesUpAfterTheTimeout() async {
        let field = FakeField(text: FocusedText(value: ""))
        let sleeps = Counter()
        let context = InsertionContext(
            before: await field.focusedText(),
            readText: { await field.focusedText() },
            sleep: { _ in await sleeps.increment() }
        )
        #expect(await context.verify("hello", timeout: .milliseconds(100), interval: .milliseconds(25)) == .unchanged)
        #expect(await sleeps.value == 4)
        let blind = InsertionContext(before: nil, readText: { nil })
        #expect(await blind.verify("hello", timeout: .seconds(1)) == .unverifiable)
    }
}

actor Counter {
    private(set) var value = 0
    @discardableResult func increment() -> Int {
        value += 1
        return value
    }
}

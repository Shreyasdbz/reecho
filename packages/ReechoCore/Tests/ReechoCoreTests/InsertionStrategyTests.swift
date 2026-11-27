import Testing

@testable import ReechoCore

@Suite struct AccessibilityStrategyTests {
    @Test func insertsAndVerifies() async {
        let field = FakeField(text: FocusedText(value: "ab", selection: 1..<1))
        let strategy = AccessibilityStrategy(writer: FakeWriter(field: field))
        #expect(await strategy.insert("X", context: context(for: field)) == .inserted(verified: true))
        #expect(await field.focusedText()?.value == "aXb")
    }

    @Test func doesNotWriteBlind() async {
        let field = FakeField(text: nil)
        let strategy = AccessibilityStrategy(writer: FakeWriter(field: field))
        guard case .failed = await strategy.insert("X", context: context(for: field)) else {
            Issue.record("an unverifiable Accessibility insert must fail")
            return
        }
    }

    @Test func failsWhenTheElementRefuses() async {
        let field = FakeField(text: FocusedText(value: ""))
        let strategy = AccessibilityStrategy(writer: FakeWriter(field: field, accepts: false))
        #expect(
            await strategy.insert("X", context: context(for: field))
                == .failed(reason: "the focused element did not accept the text"))
    }

    @Test func failsWhenTheElementAcceptsButIgnoresTheText() async {
        let field = FakeField(text: FocusedText(value: ""))
        let strategy = AccessibilityStrategy(writer: FakeWriter(field: field, ignores: true))
        #expect(
            await strategy.insert("X", context: context(for: field))
                == .failed(reason: "the element accepted the text but its content did not change"))
    }
}

@Suite struct KeyEventPlanTests {
    @Test func shortTextIsOneStroke() {
        #expect(KeyEventPlan.strokes(for: "hello") == [.text("hello")])
        #expect(KeyEventPlan.strokes(for: "").isEmpty)
    }

    @Test func longTextIsSplitWithinTheLimit() {
        let text = String(repeating: "abcdefghij", count: 5)
        let strokes = KeyEventPlan.strokes(for: text)
        #expect(strokes.count == 3)
        #expect(joined(strokes) == text)
    }

    @Test func charactersAreNeverSplit() {
        // Each of these is one character made of several UTF-16 units.
        let text = "👩🏽‍💻👨‍👩‍👧‍👦🇵🇱é🎉 東京"
        let strokes = KeyEventPlan.strokes(for: text, maxUnits: 4)
        #expect(joined(strokes) == text)
        for case .text(let piece) in strokes {
            #expect(piece.utf16.count <= 4 || piece.count == 1)
        }
    }

    @Test func lineBreaksBecomeReturn() {
        #expect(
            KeyEventPlan.strokes(for: "a\n\nb\r\nc")
                == [.text("a"), .lineBreak, .lineBreak, .text("b"), .lineBreak, .text("c")])
    }

    private func joined(_ strokes: [KeyStroke]) -> String {
        strokes.map { if case .text(let piece) = $0 { piece } else { "\n" } }.joined()
    }
}

@Suite struct KeyEventStrategyTests {
    @Test func typesAndVerifies() async {
        let field = FakeField(text: FocusedText(value: "", selection: 0..<0))
        let poster = FakePoster(field: field)
        let result = await KeyEventStrategy(poster: poster).insert("Zoë 🎉\nnext", context: context(for: field))
        #expect(result == .inserted(verified: true))
        #expect(await field.focusedText()?.value == "Zoë 🎉\nnext")
    }

    @Test func reportsUnverifiedWhenTheTextIsNotExposed() async {
        let field = FakeField(text: nil)
        let result = await KeyEventStrategy(poster: FakePoster()).insert("hi", context: context(for: field))
        #expect(result == .inserted(verified: false))
    }

    @Test func failsWhenNothingChanged() async {
        let field = FakeField(text: FocusedText(value: ""))
        let result = await KeyEventStrategy(poster: FakePoster()).insert("hi", context: context(for: field))
        #expect(result == .failed(reason: "the key events were posted but the target's text did not change"))
    }

    @Test func failsWhenEventsCannotBePosted() async {
        let field = FakeField(text: nil)
        let first = await KeyEventStrategy(poster: FakePoster(failsAt: 0)).insert("a\nb", context: context(for: field))
        #expect(first == .failed(reason: "key events could not be posted"))
        let later = await KeyEventStrategy(poster: FakePoster(failsAt: 2)).insert("a\nb", context: context(for: field))
        #expect(later == .failed(reason: "key events stopped after 2 of 3 strokes"))
    }
}

import Testing

@testable import ReechoCore

@Suite struct InsertionChainTests {
    private func chain(
        _ field: FakeField,
        _ strategies: [any InsertionStrategy],
        profiles: InsertionProfiles = InsertionProfiles()
    ) -> InsertionChain {
        InsertionChain(inspector: field, strategies: strategies, profiles: profiles, sleep: noSleep)
    }

    @Test func theFirstStrategyThatWorksEndsTheChain() async {
        let accessibility = ScriptedStrategy(.accessibility, .inserted(verified: true))
        let pasteboard = ScriptedStrategy(.pasteboard, .inserted(verified: true))
        let outcome = await chain(FakeField(), [accessibility, pasteboard]).insert("hello")
        #expect(outcome.status == .inserted(by: .accessibility, verified: true))
        #expect(outcome.isInserted)
        #expect(outcome.failureReason == nil)
        #expect(await pasteboard.inserted.isEmpty)
        #expect(await accessibility.conclusions == [false])
    }

    @Test func fallsBackToTheNextStrategy() async {
        let accessibility = ScriptedStrategy(.accessibility, .failed(reason: "no"))
        let pasteboard = ScriptedStrategy(.pasteboard, .failed(reason: "the paste was not consumed"))
        let keys = ScriptedStrategy(.keyEvents, .inserted(verified: true))
        let outcome = await chain(FakeField(), [keys, pasteboard, accessibility]).insert("hello")
        #expect(outcome.status == .inserted(by: .keyEvents, verified: true))
        #expect(outcome.attempts.map(\.kind) == [.accessibility, .pasteboard, .keyEvents])
        // Earlier strategies learn that a later one was verified; the one that inserted does not.
        #expect(await accessibility.conclusions == [true])
        #expect(await pasteboard.conclusions == [true])
        #expect(await keys.conclusions == [false])
    }

    @Test func anUnverifiedLaterStrategyIsNotEvidence() async {
        let pasteboard = ScriptedStrategy(.pasteboard, .failed(reason: "the paste was not consumed"))
        let keys = ScriptedStrategy(.keyEvents, .inserted(verified: false))
        let outcome = await chain(FakeField(), [pasteboard, keys]).insert("hello")
        #expect(outcome.status == .inserted(by: .keyEvents, verified: false))
        #expect(await pasteboard.conclusions == [false])
    }

    @Test func usesTheOrderOfTheAppsProfile() async {
        let profiles = InsertionProfiles(byBundleIdentifier: ["test.app": .pasteFirst])
        let accessibility = ScriptedStrategy(.accessibility, .inserted(verified: true))
        let pasteboard = ScriptedStrategy(.pasteboard, .inserted(verified: true))
        let outcome = await chain(FakeField(), [accessibility, pasteboard], profiles: profiles).insert("hello")
        #expect(outcome.status == .inserted(by: .pasteboard, verified: true))
        #expect(await accessibility.inserted.isEmpty)
    }

    @Test func failsWhenEveryStrategyFails() async {
        let strategies = InsertionStrategyKind.allCases.map {
            ScriptedStrategy($0, .failed(reason: "no \($0.rawValue)"))
        }
        let outcome = await chain(FakeField(), strategies).insert("hello")
        #expect(outcome.status == .failed)
        #expect(!outcome.isInserted)
        #expect(
            outcome.failureReason
                == "Not inserted (accessibility: no accessibility; pasteboard: no pasteboard; keyEvents: no keyEvents)")
        for strategy in strategies { #expect(await strategy.conclusions == [false]) }
    }

    @Test func skipsStrategiesThatAreMissingOrExcluded() async {
        let pasteboard = ScriptedStrategy(.pasteboard, .failed(reason: "no"))
        let keys = ScriptedStrategy(.keyEvents, .inserted(verified: true))
        let outcome = await chain(FakeField(), [pasteboard, keys]).insert("one\ntwo")
        #expect(outcome.status == .failed)
        #expect(outcome.attempts.map(\.skipped) == [true, false, true])
        #expect(await keys.inserted.isEmpty)
        #expect(outcome.failureReason?.contains("keyEvents: skipped, the text has line breaks") == true)
    }

    @Test func forcingRunsOnlyOneStrategy() async {
        let accessibility = ScriptedStrategy(.accessibility, .inserted(verified: true))
        let keys = ScriptedStrategy(.keyEvents, .inserted(verified: false))
        let outcome = await chain(FakeField(), [accessibility, keys]).insert("hello", forcing: .keyEvents)
        #expect(outcome.status == .inserted(by: .keyEvents, verified: false))
        #expect(await accessibility.inserted.isEmpty)
    }

    @Test(arguments: [
        (InsertionTarget(isSecureField: true), InsertionRefusal.secureField),
        (InsertionTarget(isSecureInputActive: true), .secureInputActive),
        (InsertionTarget(isAccessibilityTrusted: false), .accessibilityPermissionMissing),
        (InsertionTarget(focus: .notTextInput), .noTextInputFocused),
        // A password field wins over every other reason.
        (InsertionTarget(isAccessibilityTrusted: false, isSecureField: true, focus: .notTextInput), .secureField),
    ])
    func refusesBeforeAnyStrategyRuns(target: InsertionTarget, refusal: InsertionRefusal) async {
        let strategies = InsertionStrategyKind.allCases.map { ScriptedStrategy($0, .inserted(verified: true)) }
        for forcing in [nil] + InsertionStrategyKind.allCases.map(Optional.some) {
            let outcome = await chain(FakeField(target: target), strategies).insert("one\ntwo", forcing: forcing)
            #expect(outcome.status == .refused(refusal))
            #expect(outcome.attempts.isEmpty)
            #expect(outcome.failureReason != nil)
        }
        for strategy in strategies {
            #expect(await strategy.inserted.isEmpty)
            #expect(await strategy.conclusions.isEmpty)
        }
    }

    @Test func refusesEmptyText() async {
        let strategy = ScriptedStrategy(.accessibility, .inserted(verified: true))
        let outcome = await chain(FakeField(), [strategy]).insert("")
        #expect(outcome.status == .refused(.emptyText))
        #expect(outcome.failureReason == "Nothing to insert")
        #expect(await strategy.inserted.isEmpty)
    }

    @Test func stopsWhenFocusMovesToAPasswordFieldBetweenStrategies() async {
        let field = FakeField()
        await field.setLaterTargets([InsertionTarget(bundleIdentifier: "test.app", isSecureField: true)])
        let accessibility = ScriptedStrategy(.accessibility, .failed(reason: "no"))
        let pasteboard = ScriptedStrategy(.pasteboard, .inserted(verified: true))
        let outcome = await chain(field, [accessibility, pasteboard]).insert("hello")
        #expect(outcome.status == .refused(.secureField))
        #expect(outcome.target.isSecureField)
        #expect(await pasteboard.inserted.isEmpty)
        #expect(await accessibility.conclusions == [false])
    }

    @Test func stopsWhenAnotherAppComesToTheFrontBetweenStrategies() async {
        let field = FakeField()
        await field.setLaterTargets([InsertionTarget(bundleIdentifier: "other.app")])
        let accessibility = ScriptedStrategy(.accessibility, .failed(reason: "no"))
        let pasteboard = ScriptedStrategy(.pasteboard, .inserted(verified: true))
        let outcome = await chain(field, [accessibility, pasteboard]).insert("hello")
        #expect(outcome.status == .refused(.frontmostAppChanged))
        #expect(outcome.failureReason == "Not inserted: another app came to the front")
        #expect(await pasteboard.inserted.isEmpty)
        #expect(await accessibility.conclusions == [false])
    }

    @Test func realStrategiesFallBackAndGiveThePasteboardBack() async {
        // An app that ignores the Accessibility write and never reads the pasteboard, but takes typing.
        let field = FakeField(text: FocusedText(value: "", selection: 0..<0))
        let pasteboard = FakePasteboard(field: field, readsAfterPolls: nil)
        let chain = chain(
            field,
            [
                AccessibilityStrategy(writer: FakeWriter(field: field, ignores: true)),
                PasteboardStrategy(driver: pasteboard),
                KeyEventStrategy(poster: FakePoster(field: field)),
            ])
        let outcome = await chain.insert("Zoë 🎉")
        #expect(outcome.status == .inserted(by: .keyEvents, verified: true))
        #expect(await field.focusedText()?.value == "Zoë 🎉")
        #expect(await pasteboard.contents == "previous")
    }

    @Test func describesItselfWithoutTheText() {
        let target = InsertionTarget(bundleIdentifier: "test.app", focusedRole: "AXTextArea")
        let inserted = InsertionOutcome(
            status: .inserted(by: .pasteboard, verified: true),
            target: target,
            attempts: [
                StrategyAttempt(kind: .accessibility, result: .failed(reason: "no")),
                StrategyAttempt(kind: .pasteboard, result: .inserted(verified: true)),
            ])
        #expect(
            inserted.logDescription
                == "inserted by pasteboard (verified) in test.app, focus AXTextArea [accessibility: no; pasteboard: inserted, verified]"
        )
        let unverified = InsertionOutcome(
            status: .inserted(by: .keyEvents, verified: false),
            target: InsertionTarget(),
            attempts: [StrategyAttempt(kind: .keyEvents, result: .inserted(verified: false))])
        #expect(
            unverified.logDescription
                == "inserted by keyEvents (not verified) in unknown app, focus unknown [keyEvents: inserted, not verified]"
        )
        #expect(
            InsertionOutcome(status: .refused(.secureField), target: target).logDescription.hasPrefix(
                "refused (secureField)"))
        #expect(InsertionOutcome(status: .failed, target: target).logDescription.hasPrefix("failed in test.app"))
    }

    @Test func everyRefusalHasAReason() {
        let refusals: [InsertionRefusal] = [
            .secureField, .secureInputActive, .accessibilityPermissionMissing, .noTextInputFocused, .emptyText,
        ]
        let reasons = refusals.compactMap {
            InsertionOutcome(status: .refused($0), target: InsertionTarget()).failureReason
        }
        #expect(Set(reasons).count == refusals.count)
    }
}

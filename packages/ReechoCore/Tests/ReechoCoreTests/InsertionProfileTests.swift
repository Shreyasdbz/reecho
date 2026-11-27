import Testing

@testable import ReechoCore

@Suite struct InsertionProfileTests {
    @Test func unknownAppsUseTheStandardOrder() {
        let profiles = InsertionProfiles.measured
        #expect(profiles.profile(for: nil) == .standard)
        #expect(profiles.profile(for: "com.example.unknown") == .standard)
        #expect(InsertionProfile.standard.strategies == [.accessibility, .pasteboard, .keyEvents])
    }

    @Test func anAppWithAnEntryUsesItsOwnOrder() {
        let profiles = InsertionProfiles(byBundleIdentifier: ["a": InsertionProfile(strategies: [.keyEvents])])
        #expect(profiles.plan(for: "a", text: "hi").map(\.kind) == [.keyEvents])
        #expect(profiles.plan(for: "b", text: "hi").map(\.kind) == [.accessibility, .pasteboard, .keyEvents])
    }

    @Test func measuredAppsSkipWhatDoesNotWorkInThem() {
        let profiles = InsertionProfiles.measured
        for app in ["com.apple.Terminal", "com.apple.Safari", "com.google.Chrome"] {
            #expect(profiles.plan(for: app, text: "hi").map(\.kind) == [.pasteboard, .keyEvents])
        }
    }

    @Test func lineBreaksAreNotTypedWhereReturnMaySubmit() {
        let plan = InsertionProfiles().plan(for: "chat.app", text: "one\ntwo")
        #expect(plan.map(\.kind) == [.accessibility, .pasteboard, .keyEvents])
        #expect(plan[0].exclusion == nil)
        #expect(plan[1].exclusion == nil)
        #expect(plan[2].exclusion != nil)
        #expect(InsertionProfiles().plan(for: "chat.app", text: "one two").allSatisfy { $0.exclusion == nil })
    }

    @Test func lineBreaksAreTypedWhereReturnIsKnownToBeALineBreak() {
        let plan = InsertionProfiles.measured.plan(for: "com.apple.TextEdit", text: "one\ntwo")
        #expect(plan.allSatisfy { $0.exclusion == nil })
    }

    @Test func forcingRestrictsThePlanButKeepsTheLineBreakRule() {
        let profiles = InsertionProfiles()
        #expect(
            profiles.plan(for: "a", text: "hi", forcing: .pasteboard) == [
                PlannedStrategy(kind: .pasteboard, exclusion: nil)
            ])
        #expect(profiles.plan(for: "a", text: "a\nb", forcing: .keyEvents).first?.exclusion != nil)
    }
}

@Suite struct FocusKindTests {
    @Test func classifiesTheFocusedElement() {
        #expect(FocusKind(role: nil, hasSettableSelection: false) == .unknown)
        #expect(FocusKind(role: "AXTextArea", hasSettableSelection: false) == .textInput)
        #expect(FocusKind(role: "AXWebArea", hasSettableSelection: true) == .textInput)
        #expect(FocusKind(role: "AXList", hasSettableSelection: false) == .notTextInput)
        #expect(FocusKind(role: "AXSheet", hasSettableSelection: false) == .notTextInput)
        #expect(FocusKind(role: "AXGroup", hasSettableSelection: false) == .unknown)
    }
}

@Suite struct PasteKeyTests {
    @Test func usesTheUSKeyWhenItIsV() {
        #expect(PasteKey.keyCode { $0 == 9 ? "v" : "x" } == 9)
    }

    @Test func findsVOnAnotherLayout() {
        // Dvorak: the key that is "." on a US keyboard produces "v".
        #expect(PasteKey.keyCode { $0 == 47 ? "V" : ($0 == 9 ? "k" : nil) } == 47)
    }

    @Test func fallsBackWhenTheLayoutHasNoV() {
        #expect(PasteKey.keyCode { _ in "я" } == PasteKey.fallbackKeyCode)
    }
}

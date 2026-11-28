// HotkeyTapPolicyTests.swift
// When the key event tap is installed, kept and removed (issue #30).

import Testing

@testable import ReechoCore

@Suite struct HotkeyTapPolicyTests {
    private let full = HotkeyAccess(canConsume: true, canObserve: true)
    private let observing = HotkeyAccess(canConsume: false, canObserve: true)
    private let none = HotkeyAccess(canConsume: false, canObserve: false)

    @Test func accessMapsToTheBestTapAllowed() {
        #expect(full.permission == .granted)
        #expect(observing.permission == .listenOnly)
        #expect(none.permission == .missing)
        // An active tap without the right to observe does not occur, but must still count as active.
        #expect(HotkeyAccess(canConsume: true, canObserve: false).permission == .granted)
    }

    @Test func tapIsRemovedAsSoonAsNoTapIsAllowed() {
        #expect(HotkeyTapPolicy.action(installed: .granted, access: none) == .remove)
        #expect(HotkeyTapPolicy.action(installed: .listenOnly, access: none) == .remove)
    }

    @Test func activeTapIsReplacedWhenOnlyObservingIsAllowed() {
        #expect(HotkeyTapPolicy.action(installed: .granted, access: observing) == .install)
    }

    @Test func tapIsInstalledWhenAccessReturnsOrImproves() {
        #expect(HotkeyTapPolicy.action(installed: .missing, access: full) == .install)
        #expect(HotkeyTapPolicy.action(installed: .missing, access: observing) == .install)
        #expect(HotkeyTapPolicy.action(installed: .listenOnly, access: full) == .install)
    }

    @Test func nothingChangesWhileTheTapMatchesTheAccess() {
        #expect(HotkeyTapPolicy.action(installed: .granted, access: full) == .keep)
        #expect(HotkeyTapPolicy.action(installed: .listenOnly, access: observing) == .keep)
        #expect(HotkeyTapPolicy.action(installed: .missing, access: none) == .keep)
    }

    @Test func tapTheSystemSwitchedOffIsSwitchedOnOnlyWhileStillAllowed() {
        #expect(HotkeyTapPolicy.actionWhenDisabled(installed: .granted, access: full) == .keep)
        #expect(HotkeyTapPolicy.actionWhenDisabled(installed: .listenOnly, access: observing) == .keep)
        // Permission withdrawn: switching the tap back on is what blocked input for every app.
        #expect(HotkeyTapPolicy.actionWhenDisabled(installed: .granted, access: none) == .remove)
        #expect(HotkeyTapPolicy.actionWhenDisabled(installed: .granted, access: observing) == .remove)
        #expect(HotkeyTapPolicy.actionWhenDisabled(installed: .listenOnly, access: none) == .remove)
        #expect(HotkeyTapPolicy.actionWhenDisabled(installed: .listenOnly, access: full) == .remove)
        #expect(HotkeyTapPolicy.actionWhenDisabled(installed: .missing, access: full) == .remove)
    }
}

// AccessibilityBridge.swift
// The Accessibility side of insertion: reads the focused element of the
// frontmost app (its app, whether it is a password field, its text) and sets
// its selected text. Calls only; the decisions are in ReechoCore/Insertion.

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ReechoCore

actor AccessibilityBridge: InsertionTargetInspecting, FocusedElementWriting {
    private let systemWide: AXUIElement

    init() {
        systemWide = AXUIElementCreateSystemWide()
        // A hung target must not hold up a dictation for the default six seconds per call.
        AXUIElementSetMessagingTimeout(systemWide, 1)
    }

    func currentTarget() async -> InsertionTarget {
        let element = focusedElement()
        var pid: pid_t = 0
        if let element { AXUIElementGetPid(element, &pid) }
        let app =
            pid != 0 ? NSRunningApplication(processIdentifier: pid) : NSWorkspace.shared.frontmostApplication
        let role = element.flatMap { string(kAXRoleAttribute, of: $0) }
        return InsertionTarget(
            bundleIdentifier: app?.bundleIdentifier,
            isAccessibilityTrusted: AXIsProcessTrusted(),
            isSecureField: element.map { string(kAXSubroleAttribute, of: $0) == kAXSecureTextFieldSubrole } ?? false,
            isSecureInputActive: IsSecureEventInputEnabled(),
            focus: FocusKind(
                role: role,
                hasSettableSelection: element.map(hasSettableSelection) ?? false
            ),
            focusedRole: role
        )
    }

    func focusedText() async -> FocusedText? {
        guard let element = focusedElement(), let value = string(kAXValueAttribute, of: element) else { return nil }
        var selection: Range<Int>?
        if let raw = attribute(kAXSelectedTextRangeAttribute, of: element), CFGetTypeID(raw) == AXValueGetTypeID() {
            var range = CFRange()
            if AXValueGetValue(unsafeDowncast(raw, to: AXValue.self), .cfRange, &range), range.location >= 0 {
                selection = range.location..<(range.location + range.length)
            }
        }
        return FocusedText(value: value, selection: selection)
    }

    func replaceSelection(with text: String) async -> Bool {
        guard let element = focusedElement() else { return false }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        // Reecho's own text views (the practice field in setup) apply the Accessibility call but
        // report it as failed, which would make the chain paste the text a second time.
        if pid == ProcessInfo.processInfo.processIdentifier { return await Self.insertInOwnWindow(text) }
        guard hasSettableSelection(element) else { return false }
        return AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, text as CFString) == .success
    }

    @MainActor
    private static func insertInOwnWindow(_ text: String) -> Bool {
        guard let view = NSApplication.shared.keyWindow?.firstResponder as? NSTextView, view.isEditable else {
            return false
        }
        view.insertText(text, replacementRange: view.selectedRange())
        return true
    }

    private func hasSettableSelection(_ element: AXUIElement) -> Bool {
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &settable) == .success
            && settable.boolValue
    }

    private func focusedElement() -> AXUIElement? {
        if let element = attribute(kAXFocusedUIElementAttribute, of: systemWide) {
            return CFGetTypeID(element) == AXUIElementGetTypeID() ? unsafeDowncast(element, to: AXUIElement.self) : nil
        }
        // Some apps do not answer the system-wide query; ask the frontmost app directly.
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard let element = attribute(kAXFocusedUIElementAttribute, of: app),
            CFGetTypeID(element) == AXUIElementGetTypeID()
        else { return nil }
        return unsafeDowncast(element, to: AXUIElement.self)
    }

    private func attribute(_ name: String, of element: AXUIElement) -> AnyObject? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private func string(_ name: String, of element: AXUIElement) -> String? {
        attribute(name, of: element) as? String
    }
}

// AccessibilityBridge.swift
// The Accessibility side of insertion: reads the focused element of the
// frontmost app (its app, whether it is a password field, its text) and sets
// its selected text. Calls only; the decisions are in ReechoCore/Insertion.

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ReechoCore

struct ProcessingTargetBounds: Sendable {
    let caret: CGRect?
    let field: CGRect
    let window: CGRect
    let pid: pid_t
}

actor AccessibilityBridge: InsertionTargetInspecting, FocusedElementWriting {
    private let systemWide: AXUIElement
    private var inspectedElement: AXUIElement?
    private var streamTarget: (token: UUID, element: AXUIElement, pid: pid_t)?

    init() {
        systemWide = AXUIElementCreateSystemWide()
        // A hung target must not hold up a dictation for the default six seconds per call.
        AXUIElementSetMessagingTimeout(systemWide, 1)
    }

    func currentTarget() async -> InsertionTarget {
        streamTarget = nil
        let element = focusedElement()
        inspectedElement = element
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
            focusedRole: role,
            focusedIdentifier: pid == ProcessInfo.processInfo.processIdentifier
                ? element.flatMap { string(kAXIdentifierAttribute, of: $0) } : nil
        )
    }

    func focusedText() async -> FocusedText? {
        focusedElement().flatMap { focusedText(of: $0) }
    }

    func processingTargetBounds() -> ProcessingTargetBounds? {
        guard !Task.isCancelled, AXIsProcessTrusted(), !IsSecureEventInputEnabled(),
            let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        else { return nil }
        let deadline = ContinuousClock.now.advanced(by: .milliseconds(80))
        guard let field = focusedElement(in: pid, until: deadline),
            let role = attribute(kAXRoleAttribute, of: field, until: deadline) as? String,
            role == kAXTextFieldRole || role == kAXTextAreaRole || role == kAXComboBoxRole,
            isNonSecure(field, until: deadline),
            isEditable(field, until: deadline),
            let fieldFrame = frame(of: field, until: deadline),
            let rawWindow = attribute(
                kAXFocusedWindowAttribute, of: AXUIElementCreateApplication(pid), until: deadline),
            CFGetTypeID(rawWindow) == AXUIElementGetTypeID(),
            let window = frame(of: unsafeDowncast(rawWindow, to: AXUIElement.self), until: deadline)
        else { return nil }
        let caret = caretBounds(of: field, until: deadline)
        guard !Task.isCancelled, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
            let focused = focusedElement(in: pid, until: deadline), CFEqual(field, focused),
            isNonSecure(focused, until: deadline), !IsSecureEventInputEnabled()
        else { return nil }
        return ProcessingTargetBounds(caret: caret, field: fieldFrame, window: window, pid: pid)
    }

    private func isEditable(_ field: AXUIElement, until deadline: ContinuousClock.Instant) -> Bool {
        guard setTimeout(for: field, until: deadline) else { return false }
        defer { AXUIElementSetMessagingTimeout(field, 0) }
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(field, kAXValueAttribute as CFString, &settable) == .success
            && settable.boolValue
    }

    private func isNonSecure(_ field: AXUIElement, until deadline: ContinuousClock.Instant) -> Bool {
        guard setTimeout(for: field, until: deadline) else { return false }
        defer { AXUIElementSetMessagingTimeout(field, 0) }
        var subrole: CFTypeRef?
        switch AXUIElementCopyAttributeValue(field, kAXSubroleAttribute as CFString, &subrole) {
        case .success: return (subrole as? String) == kAXSearchFieldSubrole
        case .noValue, .attributeUnsupported: return true
        default: return false
        }
    }

    private func frame(of element: AXUIElement, until deadline: ContinuousClock.Instant) -> CGRect? {
        var point = CGPoint.zero
        var size = CGSize.zero
        guard let position = axValue(attribute(kAXPositionAttribute, of: element, until: deadline)),
            let extent = axValue(attribute(kAXSizeAttribute, of: element, until: deadline)),
            AXValueGetValue(position, .cgPoint, &point), AXValueGetValue(extent, .cgSize, &size),
            size.width > 0, size.height > 0
        else { return nil }
        return CGRect(origin: point, size: size)
    }

    private func caretBounds(of field: AXUIElement, until deadline: ContinuousClock.Instant) -> CGRect? {
        guard let selection = axValue(attribute(kAXSelectedTextRangeAttribute, of: field, until: deadline))
        else { return nil }
        var range = CFRange()
        guard AXValueGetValue(selection, .cfRange, &range), range.location >= 0, range.length == 0,
            setTimeout(for: field, until: deadline)
        else { return nil }
        defer { AXUIElementSetMessagingTimeout(field, 0) }
        var value: CFTypeRef?
        var bounds = CGRect.zero
        guard
            AXUIElementCopyParameterizedAttributeValue(
                field, kAXBoundsForRangeParameterizedAttribute as CFString, selection, &value)
                == .success,
            let rect = axValue(value), AXValueGetValue(rect, .cgRect, &bounds),
            bounds.size.width >= 0, bounds.size.height > 0
        else { return nil }
        return bounds
    }

    private func axValue(_ value: AnyObject?) -> AXValue? {
        guard let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return unsafeDowncast(value, to: AXValue.self)
    }

    private func focusedText(of element: AXUIElement, until deadline: ContinuousClock.Instant? = nil) -> FocusedText? {
        guard let value = attribute(kAXValueAttribute, of: element, until: deadline) as? String else { return nil }
        var selection: Range<Int>?
        if let raw = attribute(kAXSelectedTextRangeAttribute, of: element, until: deadline),
            CFGetTypeID(raw) == AXValueGetTypeID()
        {
            var range = CFRange()
            if AXValueGetValue(unsafeDowncast(raw, to: AXValue.self), .cfRange, &range),
                range.location >= 0, range.length >= 0, range.length <= Int.max - range.location
            {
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

    func streamingSelection(in bundleIdentifier: String, matching initial: FocusedText) async -> StreamingSelection? {
        guard let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier == bundleIdentifier,
            let element = focusedElement(), let inspectedElement, CFEqual(element, inspectedElement),
            isCurrentStreamTarget(element, pid: app.processIdentifier)
        else { return { _, _, _, _ in .interrupted } }
        var elementPID: pid_t = 0
        guard AXUIElementGetPid(element, &elementPID) == .success, elementPID == app.processIdentifier else {
            return { _, _, _, _ in .interrupted }
        }
        guard string(kAXRoleAttribute, of: element) == kAXTextAreaRole, hasSettableSelection(element) else {
            return nil
        }
        guard focusedText(of: element) == initial else { return { _, _, _, _ in .interrupted } }
        let token = UUID()
        streamTarget = (token, element, app.processIdentifier)
        return { text, before, after, deadline in
            await self.writeBurst(text, before: before, after: after, deadline: deadline, token: token)
        }
    }

    private func writeBurst(
        _ text: String, before: FocusedText, after: FocusedText, deadline: ContinuousClock.Instant, token: UUID
    ) -> StreamingWrite {
        guard let target = streamTarget, target.token == token else { return .interrupted }
        let element = target.element
        guard focusedText(of: element, until: deadline) == before,
            isCurrentStreamTarget(element, pid: target.pid, until: deadline),
            !Task.isCancelled, setTimeout(for: element, until: deadline)
        else {
            return .interrupted
        }
        let status = AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, text as CFString)
        AXUIElementSetMessagingTimeout(element, 0)
        let updated = focusedText(of: element, until: deadline)
        if updated == after { return .written }
        // A timeout or other ambiguous error could mean an edit is still arriving.
        if status == .attributeUnsupported, updated == before,
            isCurrentStreamTarget(element, pid: target.pid, until: deadline)
        {
            return .unwritten
        }
        return .interrupted
    }

    private func isCurrentStreamTarget(
        _ element: AXUIElement, pid: pid_t, until deadline: ContinuousClock.Instant? = nil
    ) -> Bool {
        let focused = deadline == nil ? focusedElement() : focusedElement(in: pid, until: deadline)
        guard let focused, CFEqual(focused, element),
            deadline == nil || setTimeout(for: focused, until: deadline)
        else { return false }
        defer { if deadline != nil { AXUIElementSetMessagingTimeout(focused, 0) } }
        var subrole: CFTypeRef?
        switch AXUIElementCopyAttributeValue(focused, kAXSubroleAttribute as CFString, &subrole) {
        case .success:
            guard let role = subrole as? String, role != kAXSecureTextFieldSubrole else { return false }
        case .noValue, .attributeUnsupported: break
        default: return false
        }
        return NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
            && AXIsProcessTrusted() && !IsSecureEventInputEnabled()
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
        return focusedElement(in: pid)
    }

    private func focusedElement(in pid: pid_t, until deadline: ContinuousClock.Instant? = nil) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        if deadline == nil { AXUIElementSetMessagingTimeout(app, 1) }
        guard let element = attribute(kAXFocusedUIElementAttribute, of: app, until: deadline),
            CFGetTypeID(element) == AXUIElementGetTypeID()
        else { return nil }
        return unsafeDowncast(element, to: AXUIElement.self)
    }

    private func attribute(
        _ name: String, of element: AXUIElement, until deadline: ContinuousClock.Instant? = nil
    ) -> AnyObject? {
        guard deadline == nil || setTimeout(for: element, until: deadline) else { return nil }
        defer { if deadline != nil { AXUIElementSetMessagingTimeout(element, 0) } }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private func setTimeout(for element: AXUIElement, until deadline: ContinuousClock.Instant?) -> Bool {
        guard let deadline else { return true }
        let remaining = ContinuousClock.now.duration(to: deadline).components
        let seconds = Float(remaining.seconds) + Float(remaining.attoseconds) / 1e18
        return seconds > 0 && AXUIElementSetMessagingTimeout(element, seconds) == .success
    }

    private func string(_ name: String, of element: AXUIElement) -> String? {
        attribute(name, of: element) as? String
    }
}

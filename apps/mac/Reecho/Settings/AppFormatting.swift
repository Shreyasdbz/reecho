// Persists explicit app formatting rules and snapshots metadata at dictation start.

import AppKit
import ApplicationServices
import Observation
import ReechoCore

@MainActor
@Observable
final class AppFormatting {
    private let defaults: UserDefaults
    private static let key = "dictation.appFormatting"
    private(set) var rules: [AppFormattingRule]
    private(set) var currentStyle: AppFormattingRule.Style = .standard

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        rules =
            defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([AppFormattingRule].self, from: $0) } ?? []
    }

    func save(_ rule: AppFormattingRule) -> Bool {
        let other = rules.filter { $0.id != rule.id }
        guard !other.contains(where: { $0.bundleIdentifier == rule.bundleIdentifier && $0.field == rule.field }),
            let data = try? JSONEncoder().encode(other + [rule])
        else { return false }
        defaults.set(data, forKey: Self.key)
        rules = other + [rule]
        return true
    }

    func remove(_ id: UUID) {
        let remaining = rules.filter { $0.id != id }
        guard let data = try? JSONEncoder().encode(remaining) else { return }
        defaults.set(data, forKey: Self.key)
        rules = remaining
    }

    func snapshot() {
        currentStyle = .standard
        guard !rules.isEmpty, let app = NSWorkspace.shared.frontmostApplication,
            let id = app.bundleIdentifier
        else { return }
        let matching = rules.filter { $0.bundleIdentifier == id }
        guard !matching.isEmpty else { return }
        let field = matching.contains { $0.field != .any } ? Self.field(in: app.processIdentifier) : nil
        currentStyle = AppFormattingRule.style(for: id, field: field, rules: matching)
    }

    private static func field(in pid: pid_t) -> AppFormattingRule.Field? {
        guard AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.05)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
            let focused, CFGetTypeID(focused) == AXUIElementGetTypeID()
        else { return nil }
        let element = unsafeDowncast(focused, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(element, 0.05)
        var role: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role) == .success else {
            return nil
        }
        switch role as? String {
        case kAXTextAreaRole: return .multiline
        case kAXTextFieldRole: return .singleLine
        case kAXComboBoxRole:
            var editable = DarwinBoolean(false)
            guard AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &editable) == .success,
                editable.boolValue
            else { return nil }
            return .singleLine
        default: return nil
        }
    }
}

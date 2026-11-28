// HotkeyTapPolicy.swift
// Decides what to do with the global key event tap as the permissions behind
// it come and go. The rule it enforces: a tap is installed only while the
// system would let the app create one of that kind right now. An active tap
// left in place after its permission is withdrawn stalls keyboard and mouse
// input for every app, so the tap is removed first and asked about second.
// Pure logic; the tap itself lives in the app target.

/// What the system lets this process do with key events at this moment, found by trying.
///
/// The Accessibility trust flag a running process reads can stay `true` after the permission is
/// withdrawn, so it cannot be the only source: `canConsume` and `canObserve` must come from
/// attempts to create a tap, which fail as soon as the permission is gone.
public struct HotkeyAccess: Sendable, Equatable {
    /// An active tap, which can keep key events from the focused app, can be created.
    public var canConsume: Bool
    /// A listen-only tap can be created.
    public var canObserve: Bool

    public init(canConsume: Bool, canObserve: Bool) {
        self.canConsume = canConsume
        self.canObserve = canObserve
    }

    /// The best tap the system would allow.
    public var permission: HotkeyPermissionState {
        canConsume ? .granted : canObserve ? .listenOnly : .missing
    }
}

/// What to do with the event tap.
public enum HotkeyTapAction: Sendable, Equatable {
    /// The installed tap, or the absence of one, matches what is allowed.
    case keep
    /// Remove the installed tap and do not install another.
    case remove
    /// Install a tap of the kind now allowed, replacing any installed one.
    case install
}

/// The rules for installing, keeping and removing the event tap.
public enum HotkeyTapPolicy {
    /// Compares the tap that is installed with what the system allows now.
    /// - Parameters:
    ///   - installed: The kind of tap in place; `.missing` for none.
    ///   - access: What the system allows, probed just now.
    public static func action(installed: HotkeyPermissionState, access: HotkeyAccess) -> HotkeyTapAction {
        let allowed = access.permission
        if allowed == installed { return .keep }
        return allowed == .missing ? .remove : .install
    }

    /// What to do when the system reports that it switched the tap off (it took too long to answer,
    /// or the user's input overrode it). The tap is switched back on only if the system would still
    /// allow a tap of that kind; otherwise it is removed, and the next `action(installed:access:)`
    /// installs whatever is allowed.
    public static func actionWhenDisabled(installed: HotkeyPermissionState, access: HotkeyAccess) -> HotkeyTapAction {
        installed != .missing && access.permission == installed ? .keep : .remove
    }
}

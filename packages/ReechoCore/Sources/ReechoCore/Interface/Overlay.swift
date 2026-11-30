// Overlay.swift
// Pure-Swift state, per-display placement and shake-to-reset gesture logic for
// Reecho's unified floating overlay (docs/design/meeting-overlay.md). Keeping
// geometry and gesture detection here lets ReechoCore test them without AppKit.

import Foundation

/// The meeting capture state surfaced by the floating overlay when enabled.
public enum MeetingOverlayState: Sendable, Equatable {
    /// No Studio recording or meeting is active.
    case inactive
    /// Studio is actively capturing audio.
    case recording(elapsedSeconds: Int, livePreview: String?)
    /// Studio capture is paused; no audio is written and the timer is frozen.
    case paused(elapsedSeconds: Int)
    /// Studio is saving, transcribing, or running speaker analysis.
    case saving(status: String)

    /// Formats elapsed seconds as `MM:SS` under one hour, or `H:MM:SS` at or above one hour.
    public static func formatElapsed(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let secs = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    /// Produces a single glanceable line from the latest non-empty live preview passage.
    /// Keeps the tail when longer than `limit` so the most recently spoken words stay visible.
    public static func previewLine(from passages: [String], limit: Int = 56) -> String? {
        guard limit > 1 else { return nil }
        for passage in passages.reversed() {
            let collapsed = passage.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard !collapsed.isEmpty else { continue }
            if collapsed.count <= limit { return collapsed }
            let suffix = collapsed.suffix(limit - 1).trimmingCharacters(in: .whitespaces)
            return "…" + suffix
        }
        return nil
    }
}

/// A 2D point in screen coordinates (origin at bottom-left, matching AppKit).
public struct OverlayPoint: Sendable, Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// A rectangle in screen coordinates (origin at bottom-left, matching AppKit).
public struct OverlayRect: Sendable, Equatable {
    public var minX: Double
    public var minY: Double
    public var width: Double
    public var height: Double

    public var maxX: Double { minX + width }
    public var maxY: Double { minY + height }
    public var midX: Double { minX + width / 2 }
    public var midY: Double { minY + height / 2 }

    public init(minX: Double, minY: Double, width: Double, height: Double) {
        self.minX = minX
        self.minY = minY
        self.width = max(0, width)
        self.height = max(0, height)
    }
}

/// Normalized position inside a display's usable frame, each axis clamped to `0...1`.
public struct OverlayNormalizedPoint: Sendable, Equatable, Codable {
    public var x: Double
    public var y: Double

    /// Bottom centre of the display's usable frame.
    public static let defaultBottomCenter = OverlayNormalizedPoint(x: 0.5, y: 0.0)

    public init(x: Double, y: Double) {
        self.x = Self.clamp(x)
        self.y = Self.clamp(y)
    }

    private static func clamp(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(1, max(0, value))
    }
}

/// Maps between per-display normalized coordinates and clamped panel origins.
public enum OverlayPlacement {
    /// Minimum distance between the visible pill edge and the display's usable frame.
    public static let edgeInset = 6.0
    /// Minimum pointer travel (points) before a mouse-down becomes a drag instead of a click.
    public static let dragThreshold = 6.0

    /// Returns the panel origin for a normalized position (or default bottom-centre if `nil`).
    public static func panelOrigin(
        for normalized: OverlayNormalizedPoint?,
        in visibleFrame: OverlayRect,
        panelSize: PillSize,
        margin: Double,
        edgeInset: Double = edgeInset
    ) -> OverlayPoint {
        let point = normalized ?? .defaultBottomCenter
        let bounds = originBounds(in: visibleFrame, panelSize: panelSize, margin: margin, edgeInset: edgeInset)
        let x = bounds.minX + point.x * bounds.width
        let y = bounds.minY + point.y * bounds.height
        return OverlayPoint(x: x.rounded(), y: y.rounded())
    }

    /// Clamps a panel origin so the visible overlay stays inside `visibleFrame` with `edgeInset`.
    public static func clampedOrigin(
        _ origin: OverlayPoint,
        in visibleFrame: OverlayRect,
        panelSize: PillSize,
        margin: Double,
        edgeInset: Double = edgeInset
    ) -> OverlayPoint {
        let bounds = originBounds(in: visibleFrame, panelSize: panelSize, margin: margin, edgeInset: edgeInset)
        let x = min(bounds.maxX, max(bounds.minX, origin.x))
        let y = min(bounds.maxY, max(bounds.minY, origin.y))
        return OverlayPoint(x: x.rounded(), y: y.rounded())
    }

    /// Converts a panel origin into normalized `0...1` coordinates within `visibleFrame`.
    public static func normalized(
        from origin: OverlayPoint,
        in visibleFrame: OverlayRect,
        panelSize: PillSize,
        margin: Double,
        edgeInset: Double = edgeInset
    ) -> OverlayNormalizedPoint {
        let bounds = originBounds(in: visibleFrame, panelSize: panelSize, margin: margin, edgeInset: edgeInset)
        let nx = bounds.width > 0 ? (origin.x - bounds.minX) / bounds.width : 0.5
        let ny = bounds.height > 0 ? (origin.y - bounds.minY) / bounds.height : 0.0
        return OverlayNormalizedPoint(x: nx, y: ny)
    }

    /// The valid range of panel origins such that the visible pill body stays inside `visibleFrame`.
    private static func originBounds(
        in visibleFrame: OverlayRect,
        panelSize: PillSize,
        margin: Double,
        edgeInset: Double
    ) -> OverlayRect {
        let minX = visibleFrame.minX + edgeInset - margin
        let maxX = max(minX, visibleFrame.maxX - edgeInset + margin - panelSize.width)
        let minY = visibleFrame.minY + edgeInset - margin
        let maxY = max(minY, visibleFrame.maxY - edgeInset + margin - panelSize.height)
        return OverlayRect(minX: minX, minY: minY, width: maxX - minX, height: maxY - minY)
    }
}

/// Remembers custom overlay positions keyed by display identifier.
public struct OverlayPositionStore: Sendable, Equatable {
    public private(set) var positions: [String: OverlayNormalizedPoint]

    public var hasCustomPositions: Bool { !positions.isEmpty }

    public init(positions: [String: OverlayNormalizedPoint] = [:]) {
        self.positions = positions
    }

    public init(storedValue: String?) {
        guard let storedValue, let data = storedValue.data(using: .utf8),
            let decoded = try? JSONDecoder().decode([String: OverlayNormalizedPoint].self, from: data)
        else {
            positions = [:]
            return
        }
        positions = decoded.mapValues { OverlayNormalizedPoint(x: $0.x, y: $0.y) }
    }

    public var storedValue: String? {
        guard !positions.isEmpty else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(positions) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func position(for displayID: String) -> OverlayNormalizedPoint? {
        positions[displayID]
    }

    public mutating func setPosition(_ point: OverlayNormalizedPoint, for displayID: String) {
        guard !displayID.isEmpty else { return }
        positions[displayID] = point
    }

    public mutating func reset(displayID: String) {
        positions.removeValue(forKey: displayID)
    }

    public mutating func resetAll() {
        positions.removeAll()
    }
}

/// Detects rapid back-and-forth direction reversals during a drag so the overlay
/// snaps back to its default bottom-centre position. Tracks horizontal and
/// vertical reversals independently so a horizontal drag followed by a vertical
/// shake (or vice versa) still triggers without releasing the pointer.
public struct DragShakeDetector: Sendable, Equatable {
    private struct AxisTracker: Sendable, Equatable {
        var direction: Int = 0
        var extreme: Double?
        var reversals: [Double] = []

        mutating func reset() {
            direction = 0
            extreme = nil
            reversals.removeAll()
        }

        mutating func record(
            coordinate: Double,
            at time: Double,
            window: Double,
            minimumSwing: Double,
            requiredReversals: Int
        ) -> Bool {
            reversals.removeAll { time - $0 > window }

            guard let currentExtreme = extreme else {
                extreme = coordinate
                return false
            }

            let delta = coordinate - currentExtreme
            if direction == 0 {
                if abs(delta) >= minimumSwing {
                    direction = delta >= 0 ? 1 : -1
                    extreme = coordinate
                }
                return false
            }

            if delta * Double(direction) > 0 {
                extreme = coordinate
                return false
            }

            if delta * Double(direction) <= -minimumSwing {
                direction = -direction
                extreme = coordinate
                reversals.append(time)
                return reversals.count >= requiredReversals
            }
            return false
        }
    }

    /// Time window (seconds) in which reversals must occur to count as a shake.
    public let window: Double
    /// Minimum travel (points) along the shake axis for each half-swing.
    public let minimumSwing: Double
    /// Number of direction reversals required to trigger a reset.
    public let requiredReversals: Int

    private var horizontal = AxisTracker()
    private var vertical = AxisTracker()
    private var lastTime: Double?

    public init(window: Double = 0.55, minimumSwing: Double = 18.0, requiredReversals: Int = 3) {
        self.window = window
        self.minimumSwing = minimumSwing
        self.requiredReversals = max(1, requiredReversals)
    }

    /// Clears all in-progress drag samples.
    public mutating func reset() {
        horizontal.reset()
        vertical.reset()
        lastTime = nil
    }

    /// Feeds a drag sample and returns `true` when rapid reversals indicate a shake-to-reset.
    public mutating func record(point: OverlayPoint, at time: Double) -> Bool {
        if let lastTime, time - lastTime > window {
            reset()
        }
        lastTime = time

        let hitX = horizontal.record(
            coordinate: point.x, at: time, window: window,
            minimumSwing: minimumSwing, requiredReversals: requiredReversals)
        let hitY = vertical.record(
            coordinate: point.y, at: time, window: window,
            minimumSwing: minimumSwing, requiredReversals: requiredReversals)
        if hitX || hitY {
            reset()
            return true
        }
        return false
    }
}

/// Action performed when the user clicks the right-edge live recording indicator.
public enum LiveIndicatorClickAction: Sendable, Equatable {
    /// Open the active note in Studio.
    case openStudio
    /// Restore the expanded floating meeting overlay that was minimized to the indicator.
    case restoreMeetingOverlay
}

/// Visibility and live state of the minimal right-edge recording indicator.
///
/// Shown by default whenever a Studio recording or meeting is active (`recording`
/// or `paused`), replaced by the richer Meeting overlay when enabled, and shown
/// again whenever the Meeting overlay is minimized. Disappears the instant
/// recording stops (`.saving` or `.inactive`).
public enum StudioRecordingIndicatorState: Sendable, Equatable {
    case hidden
    case recording
    case paused

    /// Resolves whether and how the right-edge live indicator should appear.
    public static func resolve(
        meeting: MeetingOverlayState,
        indicatorEnabled: Bool,
        meetingOverlayEnabled: Bool,
        meetingOverlayMinimized: Bool = false
    ) -> StudioRecordingIndicatorState {
        let activeState: StudioRecordingIndicatorState
        switch meeting {
        case .recording: activeState = .recording
        case .paused: activeState = .paused
        case .inactive, .saving: return .hidden
        }
        if meetingOverlayEnabled {
            return meetingOverlayMinimized ? activeState : .hidden
        }
        return indicatorEnabled ? activeState : .hidden
    }

    /// Resolves what clicking the right-edge indicator should do.
    public static func clickAction(
        meetingOverlayEnabled: Bool,
        meetingOverlayMinimized: Bool
    ) -> LiveIndicatorClickAction {
        if meetingOverlayEnabled && meetingOverlayMinimized {
            return .restoreMeetingOverlay
        }
        return .openStudio
    }

    /// Three normalized dot intensities (`0...1`) for the live-level dots inside the capsule.
    /// Static when `reduceMotion` is `true` or when paused.
    public static func dotLevels(
        state: StudioRecordingIndicatorState,
        level: Float,
        tick: Int,
        reduceMotion: Bool
    ) -> [Double] {
        guard state == .recording else {
            return [0.35, 0.35, 0.35]
        }
        let clamped = Double(min(1, max(0, level)))
        if reduceMotion {
            return [0.75, 0.95, 0.75]
        }
        let base = 0.62 + clamped * 0.38
        let phase = Double(tick) * 0.55
        let d0 = min(1, max(0.52, base * (0.76 + 0.24 * sin(phase))))
        let d1 = min(1, max(0.58, base * (0.82 + 0.18 * sin(phase + 1.1))))
        let d2 = min(1, max(0.52, base * (0.76 + 0.24 * sin(phase + 2.2))))
        return [d0, d1, d2]
    }
}

/// Docks the minimal live recording indicator vertically along the right edge of
/// a display's usable frame and remembers its vertical position per display.
public enum EdgeIndicatorPlacement {
    /// Distance from the right edge of `visibleFrame` to the indicator capsule.
    public static let rightEdgeInset = 10.0
    /// Minimum vertical inset from the top and bottom of `visibleFrame`.
    public static let verticalInset = 16.0
    /// Default vertical fraction (`0.5` = vertically centred along the right edge).
    public static let defaultNormalizedY = 0.5
    /// Standard size of the docked vertical capsule (resting, unhovered).
    public static let capsuleSize = PillSize(width: 34, height: 58)
    /// Size of the panel's hover-expanded footprint (adds quick Stop/Pause controls to the left).
    public static let expandedWidth = 108.0

    /// Returns the panel origin docked to the right edge at `normalizedY` (default `0.5`).
    public static func panelOrigin(
        for normalizedY: Double?,
        in visibleFrame: OverlayRect,
        panelSize: PillSize,
        margin: Double,
        rightInset: Double = rightEdgeInset,
        verticalInset: Double = verticalInset
    ) -> OverlayPoint {
        let fraction = clampFraction(normalizedY ?? defaultNormalizedY)
        let x = rightAlignedX(in: visibleFrame, panelSize: panelSize, margin: margin, rightInset: rightInset)
        let yBounds = verticalBounds(
            in: visibleFrame, panelSize: panelSize, margin: margin, verticalInset: verticalInset)
        let y = yBounds.minY + fraction * yBounds.height
        return OverlayPoint(x: x.rounded(), y: y.rounded())
    }

    /// Clamps a dragged origin so the indicator remains locked to the right edge and inside `visibleFrame`.
    public static func clampedOrigin(
        _ origin: OverlayPoint,
        in visibleFrame: OverlayRect,
        panelSize: PillSize,
        margin: Double,
        rightInset: Double = rightEdgeInset,
        verticalInset: Double = verticalInset
    ) -> OverlayPoint {
        let x = rightAlignedX(in: visibleFrame, panelSize: panelSize, margin: margin, rightInset: rightInset)
        let yBounds = verticalBounds(
            in: visibleFrame, panelSize: panelSize, margin: margin, verticalInset: verticalInset)
        let y = min(yBounds.maxY, max(yBounds.minY, origin.y))
        return OverlayPoint(x: x.rounded(), y: y.rounded())
    }

    /// Converts a panel origin into a `0...1` vertical fraction within `visibleFrame`.
    public static func normalizedY(
        from origin: OverlayPoint,
        in visibleFrame: OverlayRect,
        panelSize: PillSize,
        margin: Double,
        verticalInset: Double = verticalInset
    ) -> Double {
        let yBounds = verticalBounds(
            in: visibleFrame, panelSize: panelSize, margin: margin, verticalInset: verticalInset)
        guard yBounds.height > 0 else { return defaultNormalizedY }
        return clampFraction((origin.y - yBounds.minY) / yBounds.height)
    }

    private static func rightAlignedX(
        in visibleFrame: OverlayRect,
        panelSize: PillSize,
        margin: Double,
        rightInset: Double
    ) -> Double {
        visibleFrame.maxX - rightInset + margin - panelSize.width
    }

    private static func verticalBounds(
        in visibleFrame: OverlayRect,
        panelSize: PillSize,
        margin: Double,
        verticalInset: Double
    ) -> OverlayRect {
        let minY = visibleFrame.minY + verticalInset - margin
        let maxY = max(minY, visibleFrame.maxY - verticalInset + margin - panelSize.height)
        return OverlayRect(minX: 0, minY: minY, width: 0, height: maxY - minY)
    }

    private static func clampFraction(_ value: Double) -> Double {
        guard value.isFinite else { return defaultNormalizedY }
        return min(1, max(0, value))
    }
}

/// Remembers the right-edge indicator's vertical position (`0...1`) keyed by display identifier.
public struct EdgeIndicatorPositionStore: Sendable, Equatable {
    public private(set) var positions: [String: Double]

    public var hasCustomPositions: Bool { !positions.isEmpty }

    public init(positions: [String: Double] = [:]) {
        self.positions = positions.mapValues { Self.clamp($0) }
    }

    public init(storedValue: String?) {
        guard let storedValue, let data = storedValue.data(using: .utf8),
            let decoded = try? JSONDecoder().decode([String: Double].self, from: data)
        else {
            positions = [:]
            return
        }
        positions = decoded.mapValues { Self.clamp($0) }
    }

    public var storedValue: String? {
        guard !positions.isEmpty else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(positions) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func normalizedY(for displayID: String) -> Double? {
        positions[displayID]
    }

    public mutating func setNormalizedY(_ value: Double, for displayID: String) {
        guard !displayID.isEmpty else { return }
        positions[displayID] = Self.clamp(value)
    }

    public mutating func resetAll() {
        positions.removeAll()
    }

    private static func clamp(_ value: Double) -> Double {
        guard value.isFinite else { return EdgeIndicatorPlacement.defaultNormalizedY }
        return min(1, max(0, value))
    }
}

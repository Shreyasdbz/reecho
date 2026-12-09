// Resolves processing feedback and positions a passive indicator beside a trustworthy target.

import Foundation

/// Processing uses the ordinary pill unless a safe target fits on screen.
public enum TargetProcessingFeedback: Equatable, Sendable {
    case hidden, pill
    case target(CGPoint)

    /// The shared accessibility text for both processing surfaces.
    public static let accessibilityLabel = "Reecho: processing"

    /// The size of the visible target indicator.
    public static let size = CGSize(width: 48, height: 22)

    /// Near-target feedback covers processing through insertion, as the ordinary pill does.
    public static func isActive(in state: DictationState) -> Bool {
        state == .processing || state == .inserting
    }

    /// Choose a surface using AppKit screen coordinates. Only affirmative security checks opt in.
    public static func resolve(
        state: DictationState, indicatorVisible: Bool, safe: Bool, caret: CGRect?,
        field: CGRect?, window: CGRect?, visibleFrames: [CGRect]
    ) -> Self {
        guard isActive(in: state), indicatorVisible else { return .hidden }
        guard safe, let field, reliable(field), let window, reliable(window),
            window.insetBy(dx: -1, dy: -1).contains(field)
        else { return .pill }

        let gap = 6.0
        if let caret, reliable(caret, allowsZeroWidth: true), caret.width <= 4, caret.height <= 100,
            field.insetBy(dx: -2, dy: -2).contains(caret),
            let screen = visibleFrames.first(where: { $0.contains(CGPoint(x: caret.midX, y: caret.midY)) })
        {
            let y = caret.midY - size.height / 2
            for x in [caret.maxX + gap, caret.minX - gap - size.width] {
                let origin = CGPoint(x: x, y: y)
                if fits(origin, in: screen) { return .target(origin) }
            }
        }

        guard let screen = visibleFrames.first(where: { $0.contains(field) }) else { return .pill }
        let usable = screen.insetBy(dx: 4, dy: 4)
        let x = min(max(usable.minX, field.minX), usable.maxX - size.width)
        for y in [field.minY - gap - size.height, field.maxY + gap] {
            let origin = CGPoint(x: x, y: y)
            if fits(origin, in: screen) { return .target(origin) }
        }
        return .pill
    }

    private static func reliable(_ rect: CGRect, allowsZeroWidth: Bool = false) -> Bool {
        !rect.isNull && !rect.isInfinite && rect.minX.isFinite && rect.minY.isFinite
            && rect.maxX.isFinite && rect.maxY.isFinite && rect.height > 0
            && (rect.width > 0 || allowsZeroWidth)
    }

    private static func fits(_ origin: CGPoint, in screen: CGRect) -> Bool {
        screen.insetBy(dx: 4, dy: 4).contains(CGRect(origin: origin, size: size))
    }
}

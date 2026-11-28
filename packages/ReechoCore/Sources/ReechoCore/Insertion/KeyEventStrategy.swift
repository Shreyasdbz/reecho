// KeyEventStrategy.swift
// Inserts by typing: the text is split into key strokes that each carry a
// short piece of Unicode text, with line breaks sent as the Return key.

/// One synthetic key press.
public enum KeyStroke: Sendable, Equatable {
    /// A key press that carries text instead of a key code's own character.
    case text(String)
    /// The Return key.
    case lineBreak
}

public enum KeyEventPlan {
    /// The most UTF-16 units one key event can carry.
    public static let unitsPerEvent = 20

    /// Splits `text` into key strokes. A character (including a multi-scalar emoji) is never split
    /// across two strokes unless it alone is longer than `maxUnits`.
    public static func strokes(for text: String, maxUnits: Int = unitsPerEvent) -> [KeyStroke] {
        var strokes: [KeyStroke] = []
        var piece = ""
        var units = 0
        func flush() {
            if !piece.isEmpty { strokes.append(.text(piece)) }
            piece = ""
            units = 0
        }
        for character in text {
            if character.isNewline {
                flush()
                strokes.append(.lineBreak)
                continue
            }
            let count = character.utf16.count
            if units + count > maxUnits { flush() }
            piece.append(character)
            units += count
        }
        flush()
        return strokes
    }
}

/// Posts key events. Implemented in the app target with CGEvent.
public protocol KeyEventPosting: Sendable {
    /// Posts the key down and key up of one stroke.
    /// - Returns: `false` when the event could not be created or posted.
    func post(_ stroke: KeyStroke) async -> Bool
}

public struct KeyEventStrategy: InsertionStrategy {
    public let kind = InsertionStrategyKind.keyEvents
    private let poster: any KeyEventPosting
    private let strokeInterval: Duration

    /// - Parameter strokeInterval: Pause between strokes, so a slow target does not drop or reorder them.
    public init(poster: any KeyEventPosting, strokeInterval: Duration = .milliseconds(4)) {
        self.poster = poster
        self.strokeInterval = strokeInterval
    }

    public func insert(_ text: String, context: InsertionContext) async -> StrategyResult {
        let strokes = KeyEventPlan.strokes(for: text)
        for (index, stroke) in strokes.enumerated() {
            guard await poster.post(stroke) else {
                return .failed(
                    reason: index == 0
                        ? "key events could not be posted"
                        : "key events stopped after \(index) of \(strokes.count) strokes"
                )
            }
            await context.sleep(strokeInterval)
        }
        switch await context.verify(text, timeout: .milliseconds(500)) {
        case .confirmed, .changed:
            return .inserted(verified: true)
        case .unverifiable:
            return .inserted(verified: false)
        case .unchanged:
            return .failed(reason: "the key events were posted but the target's text did not change")
        }
    }
}

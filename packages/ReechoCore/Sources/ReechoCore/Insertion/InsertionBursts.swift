// Plans a few word-boundary edits and stops safely when one cannot be confirmed.

/// The result of one guarded edit in a pinned editor.
public enum StreamingWrite: Sendable {
    /// The editor shows the expected text and caret.
    case written
    /// The editor refused the edit and is still focused at its previous text and caret.
    case unwritten
    /// Focus, selection or text changed unexpectedly, or the outcome is unknown.
    case interrupted
}

/// Writes one burst before the deadline if the pinned field still matches the first snapshot, then checks the second.
public typealias StreamingSelection =
    @Sendable (String, FocusedText, FocusedText, ContinuousClock.Instant) async -> StreamingWrite

enum InsertionBursts {
    static func plan(for text: String) -> [String]? {
        guard text.utf16.count <= 4096, !text.contains(where: { $0.isNewline && $0 != "\n" }) else { return nil }
        let starts = text.indices.dropFirst().filter { index in
            !text[index].isWhitespace && text[text.index(before: index)].isWhitespace
        }
        guard starts.count >= 3 else { return nil }
        let first = starts[starts.count / 3]
        let second = starts[starts.count * 2 / 3]
        return [String(text[..<first]), String(text[first..<second]), String(text[second...])]
    }

    static func write(
        _ bursts: [String], using write: StreamingSelection, context: InsertionContext, before: FocusedText
    ) async -> StrategyResult? {
        let clock = ContinuousClock()
        let start = clock.now
        let deadline = start.advanced(by: .milliseconds(180))
        var previous = before
        for (index, burst) in bursts.enumerated() {
            // First edit immediately. Time spent in the editor counts toward the two intervals.
            let remaining = clock.now.duration(to: start.advanced(by: .milliseconds(index * 45)))
            if remaining > .zero { await context.sleep(remaining) }
            guard !Task.isCancelled, clock.now < deadline, let selection = previous.selection,
                let value = InsertionVerifier.expectedValue(inserting: burst, into: previous)
            else { return interrupted }
            let caret = selection.lowerBound + burst.utf16.count
            let expected = FocusedText(value: value, selection: caret..<caret)
            switch await write(burst, previous, expected, deadline) {
            case .written: previous = expected
            case .unwritten where index == 0: return nil
            case .unwritten, .interrupted: return interrupted
            }
        }
        return .streamed
    }

    private static let interrupted = StrategyResult.interrupted(
        reason: "streamed insertion stopped because the editor changed or could not be checked")
}

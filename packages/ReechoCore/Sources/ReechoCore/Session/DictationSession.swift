// DictationSession.swift
// The state machine for one dictation. The UI renders from `state` only, and
// every transition is validated here so impossible sequences cannot occur.

/// The phases of a dictation.
public enum DictationState: Sendable, Equatable {
    case idle
    case recording
    case processing
    case inserting
    case failed(reason: String)

    /// No dictation is under way: a new one, or a paste-last, can start.
    public var isResting: Bool {
        switch self {
        case .idle, .failed: true
        case .recording, .processing, .inserting: false
        }
    }
}

/// Things that can happen to a dictation.
public enum DictationEvent: Sendable, Equatable {
    case startRequested
    case stopRequested
    case cancelRequested
    case transcriptReady
    case insertionFinished
    case failure(reason: String)
    /// Acknowledges a failure and returns to idle.
    case reset
}

/// A recorded state change.
public struct DictationTransition: Sendable, Equatable {
    public let from: DictationState
    public let event: DictationEvent
    public let to: DictationState
}

/// Validates and records the transitions of a dictation.
public struct DictationSession: Sendable {
    public private(set) var state: DictationState = .idle
    public private(set) var history: [DictationTransition] = []

    public init() {}

    /// The state that `event` leads to from `state`, or `nil` when the event is not allowed there.
    public static func nextState(from state: DictationState, on event: DictationEvent) -> DictationState? {
        switch (state, event) {
        case (.idle, .startRequested): .recording
        case (.recording, .stopRequested): .processing
        case (.recording, .cancelRequested), (.processing, .cancelRequested): .idle
        case (.processing, .transcriptReady): .inserting
        case (.inserting, .insertionFinished): .idle
        case (.recording, .failure(let reason)), (.processing, .failure(let reason)),
            (.inserting, .failure(let reason)):
            .failed(reason: reason)
        case (.failed, .reset): .idle
        default: nil
        }
    }

    /// Applies an event.
    /// - Returns: `false` when the event is not valid in the current state; the state is then unchanged.
    @discardableResult
    public mutating func handle(_ event: DictationEvent) -> Bool {
        guard let next = Self.nextState(from: state, on: event) else { return false }
        history.append(DictationTransition(from: state, event: event, to: next))
        state = next
        return true
    }
}

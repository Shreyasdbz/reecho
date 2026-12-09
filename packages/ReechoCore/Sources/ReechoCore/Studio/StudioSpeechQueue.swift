// Builds the Studio read-aloud queue and tracks its playback position.
import Foundation

/// The rate options applied to new read-aloud sessions.
public enum StudioSpeechRate: String, CaseIterable, Sendable {
    case slower = "Slower"
    case standard = "Normal"
    case faster = "Faster"
}

/// The text and position of each utterance in a Studio read-aloud session.
public struct StudioSpeechQueue: Equatable, Sendable {
    public struct Utterance: Equatable, Sendable {
        public let text: String
        public let passage: Int?
    }

    public enum State: Equatable, Sendable {
        case idle, reading, paused
    }

    private var utterances: [Utterance] = []
    private var index = 0
    public private(set) var state: State = .idle
    public var current: Utterance? { index < utterances.count ? utterances[index] : nil }

    public init() {}

    /// Prefer timed passages for highlighting; fall back to the readable plain text.
    public mutating func start(text: String, passages: [String] = [], speakers: [String?] = []) {
        stop()
        utterances = passages.enumerated().compactMap { index, passage in
            let dialogue = passage.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !dialogue.isEmpty else { return nil }
            let speaker = index < speakers.count ? speakers[index] : nil
            return Utterance(text: speaker.map { "\($0): \(dialogue)" } ?? dialogue, passage: index)
        }
        if utterances.isEmpty {
            let plain = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !plain.isEmpty { utterances = [Utterance(text: plain, passage: nil)] }
        }
        if !utterances.isEmpty { state = .reading }
    }

    /// Move to the next utterance without changing whether the reader is paused.
    public mutating func advance() {
        guard state != .idle else { return }
        index += 1
        if current == nil { stop() }
    }

    /// Preserve the current position for resuming.
    public mutating func pause() {
        if state == .reading { state = .paused }
    }

    /// Continue reading from the current position.
    public mutating func resume() {
        if state == .paused { state = .reading }
    }

    /// Discard the active text and position.
    public mutating func stop() {
        utterances = []
        index = 0
        state = .idle
    }
}

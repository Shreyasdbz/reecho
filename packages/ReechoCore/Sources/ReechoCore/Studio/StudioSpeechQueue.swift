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

    /// Read the saved text, using timed passages only when they align with it.
    public mutating func start(text: String, passages: [String] = [], speakers: [String?] = []) {
        stop()
        utterances = Self.alignedUtterances(text: text, passages: passages, speakers: speakers)
        if utterances.isEmpty {
            let plain = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !plain.isEmpty { utterances = [Utterance(text: plain, passage: nil)] }
        }
        if !utterances.isEmpty { state = .reading }
    }

    private static func alignedUtterances(text: String, passages: [String], speakers: [String?]) -> [Utterance] {
        guard !passages.isEmpty else { return [] }
        let savedWords = text.split(whereSeparator: \.isWhitespace)
        var offset = 0
        var aligned: [Utterance] = []
        for (index, passage) in passages.enumerated() {
            let words = passage.split(whereSeparator: \.isWhitespace)
            guard !words.isEmpty else { continue }
            let end = offset + words.count
            guard end <= savedWords.count, savedWords[offset..<end].elementsEqual(words) else { return [] }
            let dialogue = String(text[savedWords[offset].startIndex..<savedWords[end - 1].endIndex])
            let speaker = index < speakers.count ? speakers[index] : nil
            aligned.append(Utterance(text: speaker.map { "\($0): \(dialogue)" } ?? dialogue, passage: index))
            offset = end
        }
        return offset == savedWords.count ? aligned : []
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

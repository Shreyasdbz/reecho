import AVFoundation
// Drives local Studio speech and gives VoiceOver priority over synthesis.
import AppKit
import Observation
import ReechoCore

@MainActor
@Observable
final class StudioReadAloud: NSObject, AVSpeechSynthesizerDelegate {
    enum Content {
        case transcript, summary
    }

    // Retain the callback object across the actor hop; compare identity, never its contents.
    private struct UtteranceIdentity: @unchecked Sendable {
        let value: AVSpeechUtterance
    }

    static let voiceOverHelp = "Use VoiceOver’s Read All command (VO-A) to read this text."

    private(set) var voiceOverEnabled = NSWorkspace.shared.isVoiceOverEnabled
    private(set) var content: Content?
    private var queue = StudioSpeechQueue()
    private let synthesizer = AVSpeechSynthesizer()
    private var utterance: AVSpeechUtterance?
    private var voice: AVSpeechSynthesisVoice?
    private var rate: Float = AVSpeechUtteranceDefaultSpeechRate
    @ObservationIgnored private var voiceOverObservation: NSKeyValueObservation?

    var paused: Bool { queue.state == .paused }
    var passage: Int? { content == .transcript ? queue.current?.passage : nil }

    override init() {
        super.init()
        synthesizer.delegate = self
        voiceOverObservation = NSWorkspace.shared.observe(\.isVoiceOverEnabled, options: [.new]) {
            [weak self] _, change in
            guard let enabled = change.newValue else { return }
            Task { @MainActor in
                if enabled { self?.stop() }
                self?.voiceOverEnabled = NSWorkspace.shared.isVoiceOverEnabled
            }
        }
    }

    static var voices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().filter(isStock).sorted {
            ($0.name, $0.language, $0.identifier) < ($1.name, $1.language, $1.identifier)
        }
    }

    private static func isStock(_ voice: AVSpeechSynthesisVoice) -> Bool {
        voice.identifier.hasPrefix("com.apple.")
            && voice.voiceTraits.intersection([.isPersonalVoice, .isNoveltyVoice]).isEmpty
    }

    private static func installedVoice(_ identifier: String?) -> AVSpeechSynthesisVoice? {
        if let identifier, let voice = AVSpeechSynthesisVoice(identifier: identifier), isStock(voice) {
            return voice
        }
        if let system = AVSpeechSynthesisVoice(language: nil),
            let voice = AVSpeechSynthesisVoice(identifier: system.identifier), isStock(voice)
        {
            return voice
        }
        let language = AVSpeechSynthesisVoice.currentLanguageCode()
        return voices.first { $0.language == language } ?? voices.first
    }

    @discardableResult
    func start(
        _ content: Content, text: String, passages: [String] = [], speakers: [String?] = [],
        settings: ReechoSettings
    ) -> Bool {
        stop()
        guard !NSWorkspace.shared.isVoiceOverEnabled, let voice = Self.installedVoice(settings.studioSpeechVoice)
        else { return false }
        queue.start(text: text, passages: passages, speakers: speakers)
        guard queue.current != nil else { return false }
        self.content = content
        self.voice = voice
        rate =
            switch settings.studioSpeechRate {
            case .slower: AVSpeechUtteranceDefaultSpeechRate * 0.8
            case .standard: AVSpeechUtteranceDefaultSpeechRate
            case .faster: AVSpeechUtteranceDefaultSpeechRate * 1.2
            }
        speakCurrent()
        return true
    }

    func pauseOrResume() {
        guard !NSWorkspace.shared.isVoiceOverEnabled else {
            stop()
            return
        }
        if paused {
            if utterance == nil || synthesizer.continueSpeaking() {
                queue.resume()
                if utterance == nil { speakCurrent() }
            }
        } else if content != nil, synthesizer.pauseSpeaking(at: .immediate) {
            queue.pause()
        }
    }

    func stop() {
        utterance = nil
        content = nil
        queue.stop()
        voice = nil
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func speakCurrent() {
        guard !NSWorkspace.shared.isVoiceOverEnabled, let next = queue.current, let voice else {
            stop()
            return
        }
        let utterance = AVSpeechUtterance(string: next.text)
        utterance.voice = voice
        utterance.rate = rate
        self.utterance = utterance
        synthesizer.speak(utterance)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let finished = UtteranceIdentity(value: utterance)
        Task { @MainActor in
            guard self.utterance === finished.value else { return }
            self.utterance = nil
            queue.advance()
            if queue.state != .paused { speakCurrent() }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let cancelled = UtteranceIdentity(value: utterance)
        Task { @MainActor in
            if self.utterance === cancelled.value { stop() }
        }
    }
}

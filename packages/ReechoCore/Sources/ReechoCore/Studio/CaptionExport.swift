// Renders existing Studio passage text and timing as local subtitle sidecars.

#if os(macOS)
    import Foundation

    /// Deterministic caption export from recording-relative transcript passages.
    public enum CaptionExport {
        /// The subtitle file format and its filename extension.
        public enum Format: String, CaseIterable, Sendable {
            case srt, vtt
        }

        /// Explains why captions cannot be exported and how to recover when possible.
        public enum Unavailable: String, LocalizedError {
            case needsTimings = "In Studio, choose Generate Playback Timings below the transcript."
            case noTranscript = "In Studio, choose Transcribe Recording to create captions."
            case noSpeech = "No speech was detected in this recording."
            case invalidTimings = "This recording’s playback timings can’t be used to export captions."
            case openRecording = "Open this recording in Studio to load its transcript and playback timings."

            public var errorDescription: String? { rawValue }
        }

        /// Maps passage data to export guidance, consulting the plain transcript only when no timed dialogue exists.
        public static func unavailable(
            transcript: @autoclosure () throws -> String?, passages: [MemoPassage]
        ) rethrows -> Unavailable? {
            do {
                _ = try makeCues(passages)
                return nil
            } catch ExportError.noTimedPassages {
                guard let text = try transcript() else { return .noTranscript }
                guard !text.allSatisfy(\.isWhitespace) else { return .noSpeech }
                return passages.isEmpty ? .needsTimings : .invalidTimings
            } catch {
                return .invalidTimings
            }
        }

        /// A recording cannot be exported without usable caption intervals.
        public enum ExportError: LocalizedError {
            case noTimedPassages
            case invalidTiming

            public var errorDescription: String? {
                switch self {
                case .noTimedPassages: "This recording doesn’t have timed captions."
                case .invalidTiming: "The transcript timing can’t be used to export captions."
                }
            }
        }

        static let lineLimit = 42
        static let durationLimit = 6_000
        private static let unspacedTerminators = "。！？"
        private static let sentenceClosers = "\"'”’»)]}」』】）》〉"

        /// Returns UTF-8 subtitle text without changing the recorded passages.
        public static func render(
            _ passages: [MemoPassage], as format: Format, speakerTurns: [MeetingTurn] = []
        ) throws -> String {
            let cues = try makeCues(passages, speakerTurns: speakerTurns)
            let header = format == .vtt ? "WEBVTT\n\n" : ""
            let blocks = cues.enumerated().map { index, cue in
                let number = format == .srt ? "\(index + 1)\n" : ""
                let time = "\(timestamp(cue.start, format)) --> \(timestamp(cue.end, format))"
                let text = cue.lines.map { captionLine($0, as: format) }.joined(separator: "\n")
                return number + time + "\n" + text
            }
            return header + blocks.joined(separator: "\n\n") + "\n"
        }

        struct Cue {
            var start: Int
            var end: Int
            var lines: [String]
        }

        static func makeCues(
            _ passages: [MemoPassage], speakerTurns: [MeetingTurn] = []
        ) throws -> [Cue] {
            let speakers = MeetingTurn.passageSpeakers(for: passages, turns: speakerTurns)
            let timed = try zip(passages, speakers).compactMap {
                passage, speaker -> (start: Int, end: Int, text: String, speaker: String?)? in
                guard !passage.text.allSatisfy(\.isWhitespace) else { return nil }
                guard (0...Double(UInt32.max)).contains(passage.start),
                    (passage.start...Double(UInt32.max)).contains(passage.end)
                else { throw ExportError.invalidTiming }
                return (
                    Int((passage.start * 1_000).rounded()), Int((passage.end * 1_000).rounded()),
                    passage.text, speaker?.name
                )
            }
            guard !timed.isEmpty else { throw ExportError.noTimedPassages }
            var result: [Cue] = []
            for passage in timed.enumerated().sorted(by: {
                ($0.element.start, $0.offset) < ($1.element.start, $1.offset)
            }).map(\.element) {
                let start = max(passage.start, result.last?.end ?? 0)
                let available = passage.end - start
                guard available > 0 else { throw ExportError.invalidTiming }
                let expectedCues = (available + durationLimit - 1) / durationLimit
                let budget = max(1, (passage.text.count + expectedCues - 1) / expectedCues)
                let chunks = wrappedCues(passage.text, budget: budget)
                guard chunks.count <= available else { throw ExportError.invalidTiming }

                let weights = chunks.map { $0.reduce(0) { $0 + $1.count } }
                let total = weights.reduce(0, +)
                var used = 0
                var cursor = start
                for (index, lines) in chunks.enumerated() {
                    used += weights[index]
                    let proportion = Double(used) / Double(total)
                    let idealEnd = start + Int((Double(available) * proportion).rounded())
                    let limit = passage.end - (chunks.count - index - 1)
                    let nextStart = max(cursor + 1, min(idealEnd, limit))
                    let end = min(nextStart, cursor + durationLimit)
                    let displayLines: [String]
                    if index == 0, let speaker = passage.speaker {
                        let labeled = "\(speaker): \(lines.joined(separator: " "))"
                        displayLines = wrappedCues(labeled, budget: .max, splitSentences: false).flatMap { $0 }
                    } else {
                        displayLines = lines
                    }
                    result.append(Cue(start: cursor, end: end, lines: displayLines))
                    cursor = nextStart
                }
            }
            return result
        }

        private static func wrappedCues(_ text: String, budget: Int, splitSentences: Bool = true) -> [[String]] {
            var chunks: [[String]] = []
            var lines: [String] = []
            var length = 0
            func finishCue() {
                guard !lines.isEmpty else { return }
                chunks.append(lines)
                lines = []
                length = 0
            }

            let words = text.split(whereSeparator: \.isWhitespace)
            for word in words.lazy.flatMap({ splitSentences ? splitUnspacedSentences($0) : [$0] }) {
                var remaining = word[...]
                while !remaining.isEmpty {
                    let piece = remaining.prefix(lineLimit)
                    remaining = remaining.dropFirst(piece.count)
                    if !lines.isEmpty, length + 1 + piece.count > budget { finishCue() }
                    let fitsLine = lines.last.map { $0.count + 1 + piece.count <= lineLimit } ?? false
                    if !fitsLine, lines.count == 2 { finishCue() }
                    if !lines.isEmpty { length += 1 }
                    if fitsLine {
                        lines[lines.count - 1] += " " + piece
                    } else {
                        lines.append(String(piece))
                    }
                    length += piece.count
                }
                if splitSentences, endsSentence(word) { finishCue() }
            }
            finishCue()
            return chunks
        }

        private static func splitUnspacedSentences(_ word: Substring) -> [Substring] {
            var segments: [Substring] = []
            var start = word.startIndex
            var atBoundary = false
            for index in word.indices {
                let character = word[index]
                if unspacedTerminators.contains(character) {
                    atBoundary = true
                } else if atBoundary, !sentenceClosers.contains(character) {
                    segments.append(word[start..<index])
                    start = index
                    atBoundary = false
                }
            }
            segments.append(word[start...])
            return segments
        }

        private static func endsSentence(_ word: Substring) -> Bool {
            guard let last = word.reversed().first(where: { !sentenceClosers.contains($0) }) else { return false }
            return ".!?…".contains(last) || unspacedTerminators.contains(last)
        }

        private static func timestamp(_ milliseconds: Int, _ format: Format) -> String {
            let hours = milliseconds / 3_600_000
            let minutes = milliseconds / 60_000 % 60
            let seconds = milliseconds / 1_000 % 60
            let separator = format == .srt ? "," : "."
            return String(format: "%02d:%02d:%02d%@%03d", hours, minutes, seconds, separator, milliseconds % 1_000)
        }

        private static func captionLine(_ line: String, as format: Format) -> String {
            let clean = line.replacingOccurrences(of: "\0", with: "\u{FFFD}")
            guard format == .vtt else { return clean }
            return
                clean
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
        }
    }
#endif

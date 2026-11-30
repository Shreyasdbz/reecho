// Selects and validates excerpts from the canonical Studio transcript.
#if os(macOS)
    import CryptoKit
    import Foundation

    /// Whether a local provider can run without installing anything.
    public enum SummaryAvailability: Equatable, Sendable {
        case available, deviceNotEligible, appleIntelligenceNotEnabled, modelNotReady, unavailable
    }

    /// Local inference may choose IDs but cannot supply any prose or timestamps.
    public protocol SummaryProvider: Sendable {
        var id: String { get }
        var availability: SummaryAvailability { get }
        func select(from excerpts: [SummaryExcerpt], meeting: Bool) async throws -> SummarySelection
    }

    /// A bounded excerpt from the saved transcript and its optional playback address.
    public struct SummaryExcerpt: Equatable, Sendable {
        public let id: Int
        public let text: String
        public let start: TimeInterval?
    }

    /// The provider's proposed choices, still untrusted.
    public struct SummarySelection: Codable, Equatable, Sendable {
        public let paragraph: [Int]?
        public let overview: [Int]
        public let keyPoints: [Int]
        public let actions: [Int]
        public let decisions: [Int]

        public init(overview: [Int], keyPoints: [Int], actions: [Int] = [], decisions: [Int] = []) {
            paragraph = nil
            self.overview = overview
            self.keyPoints = keyPoints
            self.actions = actions
            self.decisions = decisions
        }

        public init(paragraph: [Int]) {
            self.paragraph = paragraph
            overview = []
            keyPoints = []
            actions = []
            decisions = []
        }

        fileprivate var ids: [Int] { paragraph ?? (overview + keyPoints + actions + decisions) }
    }

    /// The source snapshot used to validate both generation and later reads.
    public struct SummarySource: Sendable {
        let hash: String
        let meeting: Bool
        let excerpts: [SummaryExcerpt]

        init(transcript: String, passages: [MemoPassage]?, memo: VoiceMemo) throws {
            meeting = memo.meetingOrigin != nil
            let text = Self.normalized(transcript)
            let matchingPassages = passages.flatMap {
                Self.normalized($0.map(\.text).joined(separator: " ")) == text ? $0 : nil
            }
            var excerpts: [SummaryExcerpt] = []
            func append(_ text: String, start: TimeInterval?) {
                for part in Self.parts(Self.normalized(text)) {
                    excerpts.append(SummaryExcerpt(id: excerpts.count + 1, text: part, start: start))
                }
            }
            if let matchingPassages {
                for passage in matchingPassages {
                    let start = passage.start
                    let valid =
                        start.isFinite && start >= 0 && start < (memo.duration ?? Double(UInt32.max))
                    append(passage.text, start: valid ? start : nil)
                }
            } else {
                append(text, start: nil)
            }
            self.excerpts = excerpts
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            let source = try encoder.encode(
                Fingerprint(
                    transcript: transcript, meeting: meeting,
                    excerpts: excerpts.map {
                        Position(text: $0.text, start: $0.start)
                    }))
            hash = SHA256.hash(data: source).map { String(format: "%02x", $0) }.joined()
        }

        private struct Position: Encodable {
            let text: String
            let start: TimeInterval?
        }

        private struct Fingerprint: Encodable {
            let transcript: String
            let meeting: Bool
            let excerpts: [Position]
        }

        private static func normalized(_ text: String) -> String {
            text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }

        private static func parts(_ text: String) -> [String] {
            var parts: [String] = []
            var line = ""
            func flush() {
                if !line.isEmpty { parts.append(line) }
                line = ""
            }
            for word in text.split(separator: " ") {
                if line.utf8.count + 1 + word.utf8.count > 180 { flush() }
                if word.utf8.count > 180 {
                    for scalar in word.unicodeScalars {
                        if line.utf8.count + scalar.utf8.count > 180 { flush() }
                        line.unicodeScalars.append(scalar)
                    }
                    flush()
                } else {
                    if !line.isEmpty { line += " " }
                    line += word
                }
            }
            flush()
            return parts
        }
    }

    /// A persisted derived view. Only canonical excerpts are exposed to readers.
    public struct StudioSummary: Sendable {
        public let providerID: String
        public let createdAt: Date
        public let overview: [SummaryExcerpt]
        public let keyPoints: [SummaryExcerpt]
        public let actions: [SummaryExcerpt]
        public let decisions: [SummaryExcerpt]
        public let paragraph: String
        let sidecar: Sidecar

        struct Sidecar: Codable, Equatable, Sendable {
            let version: Int
            let providerID: String
            let createdAt: Date
            let sourceHash: String
            let selection: SummarySelection
        }

        init?(sidecar: Sidecar, source: SummarySource) {
            guard sidecar.version == 1, sidecar.sourceHash == source.hash else { return nil }
            let choices = Self.validated(sidecar.selection, against: source.excerpts, meeting: source.meeting)
            guard !choices.ids.isEmpty else { return nil }
            self.sidecar = sidecar
            providerID = sidecar.providerID
            createdAt = sidecar.createdAt
            func excerpts(_ ids: [Int]) -> [SummaryExcerpt] { ids.map { source.excerpts[$0 - 1] } }
            overview = excerpts(choices.overview)
            keyPoints = excerpts(choices.keyPoints)
            actions = excerpts(choices.actions)
            decisions = excerpts(choices.decisions)
            paragraph = Self.renderParagraph(
                excerpts(Array(choices.ids.prefix(3)).sorted()), in: source.excerpts)
        }

        private static func renderParagraph(_ selected: [SummaryExcerpt], in source: [SummaryExcerpt]) -> String {
            guard let first = selected.first, let last = selected.last else { return "" }
            func endsSentence(_ excerpt: SummaryExcerpt) -> Bool {
                let text = excerpt.text.trimmingCharacters(in: CharacterSet(charactersIn: "\"'”’»」』）)]"))
                return text.last.map { ".!?…。！？؟।".contains($0) } ?? false
            }

            var paragraph = first.id > 1 && !endsSentence(source[first.id - 2]) ? "… \(first.text)" : first.text
            for (previous, next) in zip(selected, selected.dropFirst()) {
                paragraph += (next.id == previous.id + 1 ? " " : " … ") + next.text
            }
            if last.id < source.count && !endsSentence(last) { paragraph += " …" }
            return paragraph
        }

        static func validated(
            _ choices: SummarySelection, against excerpts: [SummaryExcerpt], meeting: Bool
        ) -> SummarySelection {
            let byID = Dictionary(uniqueKeysWithValues: excerpts.map { ($0.id, $0.text) })
            var seen = Set<String>()
            func take(_ ids: [Int], limit: Int) -> [Int] {
                var result: [Int] = []
                for id in ids {
                    guard let text = byID[id], !text.isEmpty, seen.insert(text.lowercased()).inserted else { continue }
                    result.append(id)
                    if result.count == limit { break }
                }
                return result.sorted()
            }
            if let paragraph = choices.paragraph {
                return SummarySelection(paragraph: take(paragraph, limit: 3))
            }
            let actions = meeting ? take(choices.actions, limit: 2) : []
            let decisions = meeting ? take(choices.decisions, limit: 2) : []
            return SummarySelection(
                overview: take(choices.overview, limit: 1), keyPoints: take(choices.keyPoints, limit: 3),
                actions: actions, decisions: decisions)
        }
    }

    /// Runs bounded map/reduce against the first installed provider, in preference order.
    public struct SummaryGenerator: Sendable {
        private let providers: [any SummaryProvider]

        public init(providers: [any SummaryProvider]) { self.providers = providers }

        public var availability: SummaryAvailability {
            provider == nil ? providers.first?.availability ?? .unavailable : .available
        }

        private var provider: (any SummaryProvider)? { providers.first { $0.availability == .available } }

        public func generate(from source: SummarySource) async throws -> StudioSummary {
            guard let provider else { throw SummaryError.unavailable }
            let passages = source.excerpts
            func choose(_ excerpts: [SummaryExcerpt]) async throws -> SummarySelection {
                try Task.checkCancellation()
                let choices = try await provider.select(from: excerpts, meeting: source.meeting)
                return StudioSummary.validated(choices, against: excerpts, meeting: source.meeting)
            }
            var selections: [SummarySelection] = []
            for offset in stride(from: 0, to: passages.count, by: 16) {
                selections.append(try await choose(Array(passages[offset..<min(offset + 16, passages.count)])))
            }
            while selections.count > 1 {
                var reduced: [SummarySelection] = []
                for offset in stride(from: 0, to: selections.count, by: 2) {
                    guard offset + 1 < selections.count else {
                        reduced.append(selections[offset])
                        break
                    }
                    let ids = (selections[offset].ids + selections[offset + 1].ids).sorted()
                    reduced.append(
                        ids.isEmpty
                            ? SummarySelection(overview: [], keyPoints: [])
                            : try await choose(ids.map { passages[$0 - 1] }))
                }
                selections = reduced
            }
            try Task.checkCancellation()
            guard let selection = selections.first,
                let summary = StudioSummary(
                    sidecar: .init(
                        version: 1, providerID: provider.id, createdAt: Date(), sourceHash: source.hash,
                        selection: selection), source: source)
            else { throw SummaryError.noExcerpts }
            return summary
        }
    }

    /// A failed summary never affects the saved recording.
    public enum SummaryError: LocalizedError {
        case unavailable, noExcerpts, sourceChanged, summaryChanged

        public var errorDescription: String? {
            switch self {
            case .unavailable: "No local summary model is ready."
            case .noExcerpts: "No supported summary excerpts were found."
            case .sourceChanged: "The transcript changed. Try generating a new summary."
            case .summaryChanged: "The summary changed in the library. Reopen the recording and try again."
            }
        }
    }
#endif

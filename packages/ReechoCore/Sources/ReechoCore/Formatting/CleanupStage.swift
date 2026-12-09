// Bounds local cleanup to a single, byte-preserving deletion and an optional pipeline stage.

import Foundation

#if canImport(NaturalLanguage)
    import NaturalLanguage
#endif

/// Reviews a proposed disfluency edit without supplying any replacement text.
public protocol CleanupProvider: Sendable {
    func approves(original: String, candidate: String) async throws -> Bool
}

/// An optional, deadline-bounded review of already formatted English dictation.
public struct CleanupStage: Stage {
    public let id = "local-cleanup"
    private let provider: any CleanupProvider
    private let dictionary: (any DictionaryStore)?
    private let timeout: Duration

    public init(
        provider: any CleanupProvider, dictionary: (any DictionaryStore)? = nil, timeout: Duration = .milliseconds(250)
    ) {
        self.provider = provider
        self.dictionary = dictionary
        self.timeout = timeout
    }

    public func process(_ payload: PipelinePayload) async throws -> PipelinePayload {
        guard !payload.hasVerbatimText,
            FormatterLanguage.primarySubtag(of: payload.language) == "en",
            let candidate = Self.candidate(in: payload.text)
        else { return payload }
        if let dictionary {
            let entries = try dictionary.allEntries()
            let matcher = VocabularyMatcher(entries: entries)
            let writtenSpellings = entries.map(\.written)
            let written = VocabularyMatcher(entries: writtenSpellings.map { DictionaryEntry(term: $0) }, lexicon: nil)
            let literalSpellings = writtenSpellings.map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && !VocabularyMatcher.isMatchable($0) }
            for text in [payload.text, candidate] {
                guard matcher.apply(to: text, reportingUnchangedMatches: true).replacements.isEmpty,
                    written.apply(to: text, reportingUnchangedMatches: true).replacements.isEmpty,
                    !literalSpellings.contains(where: {
                        text.range(of: $0, options: [.literal, .caseInsensitive]) != nil
                    })
                else { return payload }
            }
        }
        guard try await approves(payload.text, candidate) else { return payload }
        var result = payload
        result.text = candidate
        return result
    }

    static func candidate(in original: String) -> String? {
        let size = original.utf8.count
        guard (40...512).contains(size),
            !containsQuoteOrNewline(in: original),
            let first = original.range(of: " the the ", options: .literal),
            original[original.index(first.lowerBound, offsetBy: 4)...].range(of: " the the ", options: .literal) == nil
        else { return nil }
        #if canImport(NaturalLanguage)
            guard !touchesName(in: original, edit: first) else { return nil }
        #else
            return nil
        #endif
        let deletion = original.index(first.lowerBound, offsetBy: 5)..<first.upperBound
        return String(original[..<deletion.lowerBound]) + original[deletion.upperBound...]
    }

    private static func containsQuoteOrNewline(in text: String) -> Bool {
        text.indices.contains { index in
            let character = text[index]
            if character.isNewline || "\"“”‘«»`".contains(character) { return true }
            guard character == "'" else { return false }
            let next = text.index(after: index)
            return index == text.startIndex || next == text.endIndex
                || !text[text.index(before: index)].isLetter || !text[next].isLetter
        }
    }

    #if canImport(NaturalLanguage)
        private static func detectedNames(in text: String, visit: (Range<String.Index>) -> Bool) {
            let tagger = NLTagger(tagSchemes: [.nameType])
            tagger.string = text
            tagger.setLanguage(.english, range: text.startIndex..<text.endIndex)
            let names: Set<NLTag> = [.personalName, .placeName, .organizationName]
            tagger.enumerateTags(
                in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType, options: [.joinNames]
            ) { tag, range in
                guard let tag, names.contains(tag) else { return true }
                return visit(range)
            }
        }

        private static func touchesName(in original: String, edit: Range<String.Index>) -> Bool {
            var touchesName = false
            detectedNames(in: original) { range in
                touchesName = range.overlaps(edit)
                return !touchesName
            }
            return touchesName
        }
    #endif

    private enum Review: Sendable {
        case decision(Bool)
        case failed, timedOut
    }

    private enum Failure: Error {
        case inference, deadline
    }

    private func approves(_ original: String, _ candidate: String) async throws -> Bool {
        try Task.checkCancellation()
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        let (stream, result) = AsyncStream.makeStream(of: Review.self, bufferingPolicy: .bufferingOldest(1))
        let work = Task.detached(priority: .userInitiated) {
            do {
                let approved = try await provider.approves(original: original, candidate: candidate)
                result.yield(clock.now < deadline ? .decision(approved) : .timedOut)
            } catch {
                result.yield(clock.now < deadline ? .failed : .timedOut)
            }
        }
        let timer = Task.detached {
            try await clock.sleep(until: deadline)
            result.yield(.timedOut)
        }
        defer {
            result.finish()
            work.cancel()
            timer.cancel()
        }
        var iterator = stream.makeAsyncIterator()
        let review = await iterator.next()
        try Task.checkCancellation()
        switch review {
        case .decision(let approved): return approved
        case .failed, nil: throw Failure.inference
        case .timedOut: throw Failure.deadline
        }
    }
}

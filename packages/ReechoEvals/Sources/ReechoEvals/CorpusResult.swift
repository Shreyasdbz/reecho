// CorpusResult.swift
// What one engine produced for each corpus recording, in a form that can be
// written to disk and scored later. Reecho's own pipeline and an external
// tool (the comparison run) are scored from the same structure by the same code.

import Foundation

/// The outcome of one recording for one engine.
public struct CorpusRecordingResult: Codable, Sendable, Equatable {
    public let id: String
    public let tags: [String]
    public let language: String
    /// Length of the recording in seconds.
    public let audioSeconds: Double
    public let reference: String
    /// Text of the first pass.
    public let hypothesis: String
    /// Milliseconds from the end of the recording to the text, first time the engine sees the recording.
    public let firstPassMilliseconds: Double
    /// The same for every later pass.
    public let warmMilliseconds: [Double]
    /// Median milliseconds per pipeline stage over the warm passes, keyed by stage identifier.
    public let stageMilliseconds: [String: Double]

    public init(
        id: String, tags: [String], language: String = "en", audioSeconds: Double, reference: String,
        hypothesis: String, firstPassMilliseconds: Double = 0, warmMilliseconds: [Double] = [],
        stageMilliseconds: [String: Double] = [:]
    ) {
        self.id = id
        self.tags = tags
        self.language = language
        self.audioSeconds = audioSeconds
        self.reference = reference
        self.hypothesis = hypothesis
        self.firstPassMilliseconds = firstPassMilliseconds
        self.warmMilliseconds = warmMilliseconds
        self.stageMilliseconds = stageMilliseconds
    }

    /// Number of words in the normalized reference.
    public var referenceWordCount: Int { WordErrorRate.normalize(reference).count }
    /// Word-level edit distance between reference and hypothesis after normalization.
    public var wordErrors: Int {
        WordErrorRate.editDistance(
            reference: WordErrorRate.normalize(reference), hypothesis: WordErrorRate.normalize(hypothesis))
    }
    /// Whether the recording holds no speech.
    public var isNoSpeech: Bool { referenceWordCount == 0 }
}

/// Word error rate over a group of recordings.
public struct WordErrorSummary: Sendable, Equatable {
    public let recordings: Int
    public let words: Int
    public let errors: Int
    /// Errors divided by reference words; 0 when there are no words.
    public var rate: Double { words > 0 ? Double(errors) / Double(words) : 0 }
}

/// Everything one engine produced on one corpus version.
public struct CorpusRun: Codable, Sendable, Equatable {
    /// Identifier of the engine or tool, for example `parakeet-tdt-v3`.
    public let engine: String
    public let corpusVersion: String
    /// Ordered stage identifiers of the pipeline; empty for an external tool.
    public let stages: [String]
    public let results: [CorpusRecordingResult]

    public init(engine: String, corpusVersion: String, stages: [String] = [], results: [CorpusRecordingResult]) {
        self.engine = engine
        self.corpusVersion = corpusVersion
        self.stages = stages
        self.results = results
    }

    /// Recordings that contain speech.
    public var speech: [CorpusRecordingResult] { results.filter { !$0.isNoSpeech } }
    /// Recordings without speech.
    public var noSpeech: [CorpusRecordingResult] { results.filter(\.isNoSpeech) }
    /// Recordings without speech for which text was produced.
    public var textOnNoSpeech: [CorpusRecordingResult] { noSpeech.filter { !$0.hypothesis.isEmpty } }

    /// Word error rate over the recordings with speech that carry `tag`, or over all of them for `nil`.
    public func wordErrors(tag: String? = nil) -> WordErrorSummary {
        let group = speech.filter { tag == nil || $0.tags.contains(tag ?? "") }
        return WordErrorSummary(
            recordings: group.count, words: group.reduce(0) { $0 + $1.referenceWordCount },
            errors: group.reduce(0) { $0 + $1.wordErrors })
    }

    /// Tags of recordings with speech, in order of first use.
    public var speechTags: [String] {
        var seen = Set<String>()
        return speech.flatMap(\.tags).filter { seen.insert($0).inserted }
    }

    /// Warm latency over every pass of the recordings with speech whose length is within `seconds`.
    public func warmLatency(audioSeconds seconds: ClosedRange<Double> = 0...Double.infinity) -> LatencyStats? {
        LatencyStats(speech.filter { seconds.contains($0.audioSeconds) }.flatMap(\.warmMilliseconds))
    }

    /// Median over the recordings with speech of each stage's warm time, keyed by stage identifier.
    public var stageMedians: [String: Double] {
        var medians: [String: Double] = [:]
        for stage in stages {
            let values = speech.compactMap { $0.stageMilliseconds[stage] }.sorted()
            if !values.isEmpty { medians[stage] = LatencyStats.percentile(0.5, of: values) }
        }
        return medians
    }

    /// Total length of the recordings in seconds.
    public var audioSeconds: Double { results.reduce(0) { $0 + $1.audioSeconds } }

    /// Reads a run written by `write(to:)`.
    public static func load(contentsOf url: URL) throws -> CorpusRun {
        try JSONDecoder().decode(CorpusRun.self, from: Data(contentsOf: url))
    }

    /// Writes the run as readable JSON with stable key order.
    public func write(to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(self).write(to: url)
    }
}

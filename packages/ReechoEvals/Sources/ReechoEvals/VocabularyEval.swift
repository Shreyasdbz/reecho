// VocabularyEval.swift
// Scores how the personal dictionary changes transcripts of recordings that
// contain dictionary terms ("hard" recordings) and recordings that only
// contain ordinary words that sound like them ("distractors"). Two numbers
// are reported together because either one alone can be gamed: hard-term
// recall (terms written the dictionary's way) and false flips (dictionary
// terms written where nobody said them).

import Foundation
import ReechoCore

/// One recording with the dictionary terms that were spoken in it.
public struct VocabularyCase: Sendable {
    public let name: String
    public let recording: PipelinePayload
    /// What was said, written the way the dictionary wants it.
    public let reference: String
    /// Whether the recording is a distractor: no dictionary term was spoken.
    public var isDistractor: Bool { !reference.isEmpty && terms.isEmpty }
    /// Dictionary terms the reference contains, as written.
    public let terms: [String]

    /// - Parameter dictionary: The written form of every dictionary entry; the ones that occur in
    ///   `reference` are the terms this recording is expected to produce.
    public init(name: String, recording: PipelinePayload, reference: String, dictionary: [String]) {
        self.name = name
        self.recording = recording
        self.reference = reference
        self.terms = dictionary.filter { VocabularyScore.occurrences(of: $0, in: reference) > 0 }
    }
}

/// Counting dictionary terms in text.
public enum VocabularyScore {
    /// How many times `term` occurs in `text` as whole words, with its exact capitalisation.
    public static func occurrences(of term: String, in text: String) -> Int {
        guard !term.isEmpty else { return 0 }
        var count = 0
        var search = text.startIndex..<text.endIndex
        while let found = text.range(of: term, range: search) {
            let before = found.lowerBound > text.startIndex ? text[text.index(before: found.lowerBound)] : " "
            let after = found.upperBound < text.endIndex ? text[found.upperBound] : " "
            if !(before.isLetter || before.isNumber), !(after.isLetter || after.isNumber) { count += 1 }
            search = found.upperBound..<text.endIndex
        }
        return count
    }
}

/// What one configuration (an "arm") wrote for one recording.
public struct VocabularyCaseResult: Sendable, Equatable {
    public let name: String
    public let reference: String
    public let hypothesis: String
    public let isDistractor: Bool
    /// Spoken occurrences of dictionary terms.
    public let expected: Int
    /// Of those, how many were written the dictionary's way.
    public let recalled: Int
    /// Dictionary terms written more often than they were spoken, with the count for each.
    public let flips: [String: Int]

    public init(name: String, reference: String, hypothesis: String, isDistractor: Bool, dictionary: [String]) {
        self.name = name
        self.reference = reference
        self.hypothesis = hypothesis
        self.isDistractor = isDistractor
        var expected = 0
        var recalled = 0
        var flips: [String: Int] = [:]
        for term in Set(dictionary) {
            let spoken = VocabularyScore.occurrences(of: term, in: reference)
            let written = VocabularyScore.occurrences(of: term, in: hypothesis)
            expected += spoken
            recalled += min(spoken, written)
            if written > spoken { flips[term] = written - spoken }
        }
        self.expected = expected
        self.recalled = recalled
        self.flips = flips
    }
}

/// The results of one arm over the corpus.
public struct VocabularyArm: Sendable {
    public let name: String
    /// What the arm is, for the report.
    public let detail: String
    public let results: [VocabularyCaseResult]
    /// Median time the arm's vocabulary work took per recording, in milliseconds, when measured.
    public let medianMilliseconds: Double?

    public init(name: String, detail: String, results: [VocabularyCaseResult], medianMilliseconds: Double? = nil) {
        self.name = name
        self.detail = detail
        self.results = results
        self.medianMilliseconds = medianMilliseconds
    }

    /// The arm scored on some of its recordings only.
    public func subset(where isIncluded: (VocabularyCaseResult) -> Bool) -> VocabularyArm {
        VocabularyArm(name: name, detail: detail, results: results.filter(isIncluded))
    }

    public var expected: Int { results.reduce(0) { $0 + $1.expected } }
    public var recalled: Int { results.reduce(0) { $0 + $1.recalled } }
    /// Share of spoken dictionary terms that were written the dictionary's way.
    public var recall: Double { expected == 0 ? 0 : Double(recalled) / Double(expected) }
    /// Dictionary terms written where they were not spoken, over all recordings.
    public var flips: Int { results.reduce(0) { $0 + $1.flips.values.reduce(0, +) } }
    public var distractors: [VocabularyCaseResult] { results.filter(\.isDistractor) }
    /// Distractor recordings with at least one false flip.
    public var flippedDistractors: Int { distractors.count { !$0.flips.isEmpty } }
    /// Share of distractor recordings with at least one false flip.
    public var falseFlipRate: Double {
        distractors.isEmpty ? 0 : Double(flippedDistractors) / Double(distractors.count)
    }
    /// Word error rate over the corpus, against references written the dictionary's way.
    public var wordErrorRate: Double {
        let words = results.reduce(0) { $0 + WordErrorRate.normalize($1.reference).count }
        let errors = results.reduce(0.0) {
            $0 + WordErrorRate.score(reference: $1.reference, hypothesis: $1.hypothesis)
                * Double(WordErrorRate.normalize($1.reference).count)
        }
        return words == 0 ? 0 : errors / Double(words)
    }
}

/// Why a vocabulary eval is not accepted.
public enum VocabularyEvalError: Error, Equatable, CustomStringConvertible {
    /// The corpus has no recording with a dictionary term, or no distractor.
    case corpusCannotTell(String)
    /// The dictionary arm recalled no more terms than the arm without a dictionary.
    case dictionaryHasNoEffect(baseline: Int, dictionary: Int)

    public var description: String {
        switch self {
        case .corpusCannotTell(let what): "The corpus cannot measure the dictionary: \(what)."
        case .dictionaryHasNoEffect(let baseline, let dictionary):
            "The dictionary arm recalled \(dictionary) terms and the arm without a dictionary \(baseline): "
                + "the vocabulary stage does nothing."
        }
    }
}

/// A vocabulary eval: the same recordings through several arms.
public struct VocabularyReport: Sendable {
    public let engineID: String
    public let machine: String
    public let notes: [String]
    /// The first arm is the baseline without a dictionary; the second is the shipped dictionary stage.
    public let arms: [VocabularyArm]
    /// The same arms scored on parts of the corpus, each with a title, for example held-out voices.
    public let subsets: [(title: String, arms: [VocabularyArm])]

    public init(
        engineID: String, machine: String, notes: [String] = [], arms: [VocabularyArm],
        subsets: [(title: String, arms: [VocabularyArm])] = []
    ) {
        self.engineID = engineID
        self.machine = machine
        self.notes = notes
        self.arms = arms
        self.subsets = subsets
    }

    /// The summary table for a set of arms.
    static func table(_ arms: [VocabularyArm]) -> [String] {
        func percent(_ value: Double) -> String { "\((value * 1_000).rounded() / 10)%" }
        var lines = [
            "| Arm | Hard-term recall | False-flip rate | False flips, all recordings | WER | Median added time |",
            "| --- | --- | --- | --- | --- | --- |",
        ]
        for arm in arms {
            let time = arm.medianMilliseconds.map { "\(($0 * 100).rounded() / 100) ms" } ?? "n/a"
            lines.append(
                "| \(arm.name) | \(percent(arm.recall)) (\(arm.recalled)/\(arm.expected)) | "
                    + "\(percent(arm.falseFlipRate)) (\(arm.flippedDistractors)/\(arm.distractors.count)) | "
                    + "\(arm.flips) | \(percent(arm.wordErrorRate)) | \(time) |")
        }
        return lines
    }

    /// Fails when the eval could not have told a working dictionary from a broken one, or when the
    /// dictionary arm (the second) recalled no more terms than the baseline (the first).
    public func verifyDictionaryHasEffect() throws {
        guard arms.count >= 2 else {
            throw VocabularyEvalError.corpusCannotTell("it needs a baseline and a dictionary arm")
        }
        guard arms[0].expected > 0 else {
            throw VocabularyEvalError.corpusCannotTell("no recording has a dictionary term")
        }
        guard !arms[0].distractors.isEmpty else {
            throw VocabularyEvalError.corpusCannotTell("no distractor recording")
        }
        guard arms[1].recalled > arms[0].recalled else {
            throw VocabularyEvalError.dictionaryHasNoEffect(baseline: arms[0].recalled, dictionary: arms[1].recalled)
        }
    }

    public var markdown: String {
        var lines = ["# Vocabulary eval: \(engineID)", "", "- Machine: \(machine)"]
        lines += notes.map { "- \($0)" }
        if let first = arms.first {
            lines.append(
                "- Recordings: \(first.results.count) (\(first.results.count - first.distractors.count) with "
                    + "dictionary terms, \(first.distractors.count) distractors); \(first.expected) spoken terms")
        }
        lines += [
            "",
            "Hard-term recall is the share of spoken dictionary terms written exactly the dictionary's way "
                + "(whole word, same capitalisation). A false flip is a dictionary term written where it was not "
                + "spoken; the false-flip rate is the share of distractor recordings with at least one. WER is "
                + "against references written the dictionary's way.",
            "",
        ]
        lines += Self.table(arms)
        lines.append("")
        lines += arms.map { "- **\($0.name)**: \($0.detail)" }
        for subset in subsets {
            lines += ["", "## \(subset.title)", ""] + Self.table(subset.arms)
        }
        for arm in arms.dropFirst() {
            let flipped = arm.results.filter { !$0.flips.isEmpty }
            guard !flipped.isEmpty else { continue }
            lines += ["", "## False flips: \(arm.name)", ""]
            lines += flipped.map { "- `\($0.name)` said “\($0.reference)”, written “\($0.hypothesis)”" }
        }
        if arms.count >= 2 {
            lines += [
                "", "## Transcripts", "", "| Recording | Said | " + arms.map(\.name).joined(separator: " | ") + " |",
            ]
            lines.append("| --- | --- |" + arms.map { _ in " --- |" }.joined())
            for index in arms[0].results.indices {
                let cells = arms.map { $0.results.indices.contains(index) ? $0.results[index].hypothesis : "" }
                lines.append(
                    "| \(arms[0].results[index].name) | \(arms[0].results[index].reference) | "
                        + cells.joined(separator: " | ") + " |")
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

/// Runs vocabulary arms.
public enum VocabularyEval {
    /// Runs every recording through `pipeline` once and scores what it wrote.
    /// - Parameters:
    ///   - dictionary: The written form of every dictionary entry.
    ///   - timedStageID: The stage whose median duration is reported as the arm's added time.
    public static func run(
        name: String, detail: String, pipeline: Pipeline, cases: [VocabularyCase], dictionary: [String],
        timedStageID: String? = nil
    ) async throws -> VocabularyArm {
        var results: [VocabularyCaseResult] = []
        var times: [Double] = []
        for item in cases {
            let run = try await pipeline.run(item.recording)
            results.append(
                VocabularyCaseResult(
                    name: item.name, reference: item.reference, hypothesis: run.payload.text,
                    isDistractor: item.isDistractor, dictionary: dictionary))
            times += run.reports.filter { $0.stageID == timedStageID }.map {
                TranscriptionReport.milliseconds($0.duration)
            }
        }
        return VocabularyArm(name: name, detail: detail, results: results, medianMilliseconds: median(times))
    }

    /// The middle value, or `nil` for no values.
    public static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
    }
}

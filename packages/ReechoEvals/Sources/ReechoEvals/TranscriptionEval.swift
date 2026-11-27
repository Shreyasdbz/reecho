// TranscriptionEval.swift
// Scores a dictation pipeline on recordings with known transcripts: word
// error rate per recording and overall, and the latency of every stage for
// the first pass after the engine is loaded and for the passes that follow.
// It knows nothing about a concrete engine; the caller supplies the pipeline.

import ReechoCore

/// One recording with the text that was spoken.
public struct TranscriptionCase: Sendable {
    public let name: String
    /// The recording as captured, at its own sample rate.
    public let recording: PipelinePayload
    /// What was said. Empty for a recording without speech, which must produce no text.
    public let reference: String

    public init(name: String, recording: PipelinePayload, reference: String) {
        self.name = name
        self.recording = recording
        self.reference = reference
    }
}

/// The outcome of one recording.
public struct TranscriptionCaseResult: Sendable {
    public let name: String
    /// Length of the recording in seconds.
    public let audioDuration: Double
    public let reference: String
    /// Text produced by the first pass.
    public let hypothesis: String
    /// Stage reports of every pass, in order. The first pass is the first use of the engine for this recording.
    public let passes: [[StageReport]]

    /// Number of words in the normalized reference.
    public var referenceWordCount: Int { WordErrorRate.normalize(reference).count }
    /// Word-level edit distance between reference and hypothesis after normalization.
    public var wordErrors: Int {
        WordErrorRate.editDistance(
            reference: WordErrorRate.normalize(reference), hypothesis: WordErrorRate.normalize(hypothesis))
    }
    /// Word error rate of the first pass.
    public var wordErrorRate: Double { WordErrorRate.score(reference: reference, hypothesis: hypothesis) }

    /// Duration of `stageID` in pass `pass` in milliseconds, or of the whole pipeline when `stageID` is `nil`.
    public func milliseconds(pass: Int, stageID: String? = nil) -> Double {
        passes[pass].filter { stageID == nil || $0.stageID == stageID }
            .reduce(0) { $0 + TranscriptionReport.milliseconds($1.duration) }
    }

    /// Median over the passes after the first, or `nil` when there was only one pass.
    public func warmMilliseconds(stageID: String? = nil) -> Double? {
        let values = (1..<passes.count).map { milliseconds(pass: $0, stageID: stageID) }.sorted()
        guard !values.isEmpty else { return nil }
        let middle = values.count / 2
        return values.count % 2 == 1 ? values[middle] : (values[middle - 1] + values[middle]) / 2
    }
}

/// Results over a set of recordings.
public struct TranscriptionReport: Sendable {
    /// Identifier of the engine in the pipeline.
    public let engineID: String
    /// The machine the numbers were produced on, for example "Apple M4 Pro (Virtual), macOS 26.6".
    public let machine: String
    /// Free-text notes about the corpus and the run, one per line.
    public let notes: [String]
    /// Time `SpeechEngine.prepare()` took before the first recording, when it was measured.
    public let prepareDuration: Duration?
    public let results: [TranscriptionCaseResult]

    public init(
        engineID: String, machine: String, notes: [String] = [], prepareDuration: Duration? = nil,
        results: [TranscriptionCaseResult]
    ) {
        self.engineID = engineID
        self.machine = machine
        self.notes = notes
        self.prepareDuration = prepareDuration
        self.results = results
    }

    /// Word errors over all recordings divided by all reference words.
    public var wordErrorRate: Double {
        let words = results.reduce(0) { $0 + $1.referenceWordCount }
        return words > 0 ? Double(results.reduce(0) { $0 + $1.wordErrors }) / Double(words) : 0
    }

    /// Recordings without speech that produced text.
    public var hallucinations: Int { results.count { $0.referenceWordCount == 0 && !$0.hypothesis.isEmpty } }

    static func milliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1_000 + Double(duration.components.attoseconds) / 1e15
    }

    /// The report as a Markdown document.
    public var markdown: String {
        func ms(_ value: Double?) -> String { value.map { "\(($0 * 10).rounded() / 10)" } ?? "n/a" }
        func percent(_ value: Double) -> String { "\((value * 1_000).rounded() / 10)%" }
        let stageIDs = results.first?.passes.first?.map(\.stageID) ?? []
        let silent = results.count { $0.referenceWordCount == 0 }
        var lines = [
            "# Transcription eval: \(engineID)",
            "",
            "Produced by `TranscriptionEval` on \(machine).",
        ]
        lines += notes
        lines += [
            "",
            "| Metric | Value |",
            "| --- | --- |",
            "| Recordings | \(results.count) |",
            "| Word error rate, all recordings | \(percent(wordErrorRate)) "
                + "(\(results.reduce(0) { $0 + $1.wordErrors }) errors in "
                + "\(results.reduce(0) { $0 + $1.referenceWordCount }) words) |",
            "| Recordings without speech that produced text | \(hallucinations) of \(silent) |",
            "| Engine prepare (verify, load and warm up the model) | "
                + "\(ms(prepareDuration.map(Self.milliseconds))) ms |",
            "",
            "## Per recording",
            "",
            "First pass is the first time the pipeline sees the recording after the engine is prepared;",
            "warm is the median of the later passes. Times are milliseconds for the whole pipeline.",
            "",
            "| Recording | Audio (s) | Words | WER | First pass (ms) | Warm (ms) |",
            "| --- | --- | --- | --- | --- | --- |",
        ]
        for result in results {
            lines.append(
                "| \(result.name) | \(ms(result.audioDuration)) | \(result.referenceWordCount) "
                    + "| \(percent(result.wordErrorRate)) | \(ms(result.milliseconds(pass: 0))) "
                    + "| \(ms(result.warmMilliseconds())) |")
        }
        lines += [
            "",
            "## Per stage",
            "",
            "Milliseconds per stage, first pass / warm.",
            "",
            "| Recording | " + stageIDs.joined(separator: " | ") + " |",
            "| --- |" + String(repeating: " --- |", count: stageIDs.count),
        ]
        for result in results {
            let cells = stageIDs.map { id in
                "\(ms(result.milliseconds(pass: 0, stageID: id))) / \(ms(result.warmMilliseconds(stageID: id)))"
            }
            lines.append("| \(result.name) | " + cells.joined(separator: " | ") + " |")
        }
        lines += ["", "## Transcripts", ""]
        for result in results {
            lines += [
                "- **\(result.name)**", "  - reference: \(result.reference.isEmpty ? "(no speech)" : result.reference)",
                "  - output: \(result.hypothesis.isEmpty ? "(no text)" : result.hypothesis)",
            ]
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

/// Runs a pipeline over recordings with known transcripts.
public enum TranscriptionEval {
    /// Runs every recording through `pipeline` `passes` times, one whole pass over the corpus after another.
    /// - Parameter passes: At least 1. The first pass gives the text and the first-pass latency.
    public static func run(pipeline: Pipeline, cases: [TranscriptionCase], passes: Int = 3) async throws
        -> [TranscriptionCaseResult]
    {
        var hypotheses: [String] = []
        var reports = [[[StageReport]]](repeating: [], count: cases.count)
        for pass in 0..<max(1, passes) {
            for (index, item) in cases.enumerated() {
                let result = try await pipeline.run(item.recording)
                if pass == 0 { hypotheses.append(result.payload.text) }
                reports[index].append(result.reports)
            }
        }
        return cases.enumerated().map { index, item in
            TranscriptionCaseResult(
                name: item.name, audioDuration: item.recording.duration, reference: item.reference,
                hypothesis: hypotheses[index], passes: reports[index])
        }
    }
}

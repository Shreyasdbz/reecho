// CorpusEval.swift
// Runs a dictation pipeline over the corpus and records, per recording, the
// text and the time from the end of the recording to the text: once for the
// first time the engine sees the recording and once per later (warm) pass.

import ReechoCore

/// Runs a pipeline over corpus recordings.
public enum CorpusEval {
    /// One recording ready to be run.
    public struct Item: Sendable {
        public let recording: CorpusManifest.Recording
        public let payload: PipelinePayload

        public init(recording: CorpusManifest.Recording, payload: PipelinePayload) {
            self.recording = recording
            self.payload = payload
        }
    }

    /// Builds the audio of every recording in `manifest`.
    public static func items(manifest: CorpusManifest, load: CorpusAudio.Loader) throws -> [Item] {
        try manifest.recordings.map { Item(recording: $0, payload: try CorpusAudio.payload(for: $0, load: load)) }
    }

    /// Runs every item through `pipeline` `passes` times, one whole pass over the corpus after another.
    /// - Parameter passes: At least 1. The first pass gives the text and the first-pass latency.
    public static func run(
        pipeline: Pipeline, engine: String, corpusVersion: String, items: [Item], passes: Int = 4
    ) async throws -> CorpusRun {
        var texts: [String] = []
        var reports = [[[StageReport]]](repeating: [], count: items.count)
        for pass in 0..<max(1, passes) {
            for (index, item) in items.enumerated() {
                let result = try await pipeline.run(item.payload)
                if pass == 0 { texts.append(result.payload.text) }
                reports[index].append(result.reports)
            }
        }
        let stages = reports.first?.first?.map(\.stageID) ?? []
        let results = items.enumerated().map { index, item in
            let totals = reports[index].map { pass in
                pass.reduce(0) { $0 + TranscriptionReport.milliseconds($1.duration) }
            }
            var stageMilliseconds: [String: Double] = [:]
            for stage in stages {
                let values = reports[index].dropFirst().map { pass in
                    pass.filter { $0.stageID == stage }
                        .reduce(0) { $0 + TranscriptionReport.milliseconds($1.duration) }
                }
                if !values.isEmpty { stageMilliseconds[stage] = LatencyStats.percentile(0.5, of: values.sorted()) }
            }
            return CorpusRecordingResult(
                id: item.recording.id, tags: item.recording.tags, language: item.recording.language,
                audioSeconds: item.payload.duration, reference: item.recording.reference,
                hypothesis: texts[index], firstPassMilliseconds: totals[0],
                warmMilliseconds: Array(totals.dropFirst()), stageMilliseconds: stageMilliseconds)
        }
        return CorpusRun(engine: engine, corpusVersion: corpusVersion, stages: stages, results: results)
    }
}

// BaselineReport.swift
// The Tier 0 baseline as one Markdown document: the corpus, the machine, how
// to reproduce the run, each target with its verdict, and the measurements
// behind them. Every number in it comes from the structures passed in.

/// Everything measured in one run of the eval suite.
public struct BaselineReport: Sendable {
    /// The machine the numbers were produced on.
    public var machine: String
    /// The command that reproduces the run.
    public var command: String
    /// Free-text notes, one per line.
    public var notes: [String]
    public var manifest: CorpusManifest
    /// Reecho's pipeline on the corpus.
    public var run: CorpusRun
    /// Other engines on the same corpus and machine.
    public var comparisons: [CorpusRun]
    /// Milliseconds from the end of the recording to the text in a new process, engine not yet loaded.
    public var coldMilliseconds: [Double]
    /// Milliseconds `SpeechEngine.prepare()` took in each new process.
    public var prepareMilliseconds: [Double]
    /// Idle samples for the diagnostics table and, for Reecho.app, the targets.
    public var idle: [IdleSample]

    public init(
        machine: String, command: String, notes: [String] = [], manifest: CorpusManifest, run: CorpusRun,
        comparisons: [CorpusRun] = [], coldMilliseconds: [Double] = [], prepareMilliseconds: [Double] = [],
        idle: [IdleSample] = []
    ) {
        self.machine = machine
        self.command = command
        self.notes = notes
        self.manifest = manifest
        self.run = run
        self.comparisons = comparisons
        self.coldMilliseconds = coldMilliseconds
        self.prepareMilliseconds = prepareMilliseconds
        self.idle = idle
    }

    static func ms(_ value: Double?) -> String { value.map { "\(($0 * 10).rounded() / 10)" } ?? "n/a" }
    static func percent(_ value: Double) -> String { "\((value * 1_000).rounded() / 10)%" }
    static func stats(_ stats: LatencyStats?) -> String {
        guard let stats else { return "n/a | n/a | n/a | 0" }
        return "\(ms(stats.p50)) | \(ms(stats.p95)) | \(ms(stats.maximum)) | \(stats.count)"
    }

    /// The report as a Markdown document.
    public var markdown: String {
        let engines = [run] + comparisons
        var lines = [
            "# Tier 0 baseline: \(run.engine)", "",
            "Produced by the eval suite on \(machine).", "",
            "Reproduce with `\(command)`.", "",
        ]
        lines += notes
        lines += [
            "", "## Corpus", "",
            "Version \(manifest.version): \(run.results.count) recordings, "
                + "\(Self.ms(run.audioSeconds / 60)) minutes of audio, \(run.wordErrors().words) reference words.",
            "", "## Targets", "", "| Metric | Target | Measured | Verdict |", "| --- | --- | --- | --- |",
        ]
        for check in Tier0Targets.checks(run: run, comparisons: comparisons, idle: idle) {
            lines.append("| \(check.metric) | \(check.target) | \(check.measured) | \(check.verdict.rawValue) |")
        }

        lines += [
            "", "## Word error rate", "",
            "Errors over reference words (recordings). A recording with several tags counts in each.", "",
            "| Tag | " + engines.map(\.engine).joined(separator: " | ") + " |",
            "| --- |" + String(repeating: " --- |", count: engines.count),
        ]
        for tag in [nil] + run.speechTags.map(Optional.some) {
            let cells = engines.map { engine in
                let summary = engine.wordErrors(tag: tag)
                return "\(Self.percent(summary.rate)) (\(summary.errors) / \(summary.words), \(summary.recordings))"
            }
            lines.append("| \(tag ?? "all speech") | " + cells.joined(separator: " | ") + " |")
        }

        lines += ["", "## Recordings without speech", ""]
        for engine in engines {
            lines.append(
                "- **\(engine.engine)**: text on \(engine.textOnNoSpeech.count) of \(engine.noSpeech.count).")
            for result in engine.textOnNoSpeech {
                lines.append("  - \(result.id): \(result.hypothesis)")
            }
        }

        lines += [
            "", "## Latency", "",
            "Milliseconds from the end of the recording to the text. Warm: engine loaded, every pass after",
            "the first. Cold: a new process per recording, model on disk, engine not loaded.", "",
            "| Engine | Condition | p50 | p95 | max | runs |", "| --- | --- | --- | --- | --- | --- |",
        ]
        for engine in engines {
            lines.append(
                "| \(engine.engine) | warm, 8 to 12 s recordings | "
                    + Self.stats(engine.warmLatency(audioSeconds: Tier0Targets.tenSecondUtterance)) + " |")
            lines.append("| \(engine.engine) | warm, all speech | " + Self.stats(engine.warmLatency()) + " |")
        }
        lines.append("| \(run.engine) | cold | " + Self.stats(LatencyStats(coldMilliseconds)) + " |")
        lines.append("| \(run.engine) | engine prepare | " + Self.stats(LatencyStats(prepareMilliseconds)) + " |")

        if !run.stages.isEmpty {
            let medians = run.stageMedians
            let header: String = run.stages.joined(separator: " | ")
            let cells: [String] = run.stages.map { Self.ms(medians[$0]) + " ms" }
            lines += ["", "## Per stage", "", "Median over the recordings with speech of each stage's warm time.", ""]
            lines.append("| \(header) |")
            lines.append("|" + String(repeating: " --- |", count: run.stages.count))
            lines.append("| \(cells.joined(separator: " | ")) |")
        }

        lines += ["", "## Idle", ""]
        if idle.isEmpty {
            lines.append("Not measured.")
        } else {
            lines += ["| Process | Observed (s) | CPU (% of one core) | Footprint (MB) |", "| --- | --- | --- | --- |"]
            for sample in idle {
                lines.append(
                    "| \(sample.process) | \(Self.ms(sample.seconds)) | "
                        + "\((sample.cpuPercent * 100).rounded() / 100) | \(Self.ms(sample.footprintMegabytes)) |")
            }
        }

        lines += ["", "## Sources and licences", "", "| Source | Licence | Files |", "| --- | --- | --- |"]
        for source in manifest.sources {
            let count = manifest.files.count { $0.source == source.id }
            lines.append(
                "| [\(source.name)](\(source.homepage)) | [\(source.licence)](\(source.licenceURL)) | \(count) |")
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

// Tier0Targets.swift
// The Tier 0 quality targets from docs/architecture/overview.md as data, and
// the comparison of a set of measurements against them. A target that the
// eval suite cannot measure is reported as not measured, never as met.

/// Whether a target holds for the measurements at hand.
public enum TargetVerdict: String, Codable, Sendable {
    case met = "met"
    case notMet = "not met"
    case notMeasured = "not measured"
}

/// One row of the comparison against the Tier 0 targets.
public struct TargetCheck: Sendable, Equatable {
    public let metric: String
    public let target: String
    public let measured: String
    public let verdict: TargetVerdict

    public init(metric: String, target: String, measured: String, verdict: TargetVerdict) {
        self.metric = metric
        self.target = target
        self.measured = measured
        self.verdict = verdict
    }
}

/// Resource use of an idle process.
public struct IdleSample: Codable, Sendable, Equatable {
    /// What was sampled, for example "Reecho.app, release build".
    public let process: String
    /// Seconds the process was observed.
    public let seconds: Double
    /// CPU time used during the observation, as a percentage of one core.
    public let cpuPercent: Double
    /// Physical memory footprint at the end of the observation, in megabytes.
    public let footprintMegabytes: Double
    /// Whether the speech model was loaded in the process. A sample without the field is read as loaded.
    public let engineLoaded: Bool

    public init(
        process: String, seconds: Double, cpuPercent: Double, footprintMegabytes: Double, engineLoaded: Bool = true
    ) {
        self.engineLoaded = engineLoaded
        self.process = process
        self.seconds = seconds
        self.cpuPercent = cpuPercent
        self.footprintMegabytes = footprintMegabytes
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        process = try values.decode(String.self, forKey: .process)
        seconds = try values.decode(Double.self, forKey: .seconds)
        cpuPercent = try values.decode(Double.self, forKey: .cpuPercent)
        footprintMegabytes = try values.decode(Double.self, forKey: .footprintMegabytes)
        engineLoaded = try values.decodeIfPresent(Bool.self, forKey: .engineLoaded) ?? true
    }
}

/// The Tier 0 targets and their evaluation.
public enum Tier0Targets {
    public static let latencyP50Milliseconds = 400.0
    public static let latencyP95Milliseconds = 700.0
    public static let idleCPUPercent = 1.0
    /// The app without a model (ADR 0006).
    public static let idleMemoryWithoutModelMegabytes = 40.0
    /// Parakeet v3 loaded: the size of its model files plus 60 MB (ADR 0006).
    public static let idleMemoryEngineLoadedMegabytes = 530.0
    /// Recording lengths counted as "a 10 s utterance".
    public static let tenSecondUtterance = 8.0...12.0

    /// Compares measurements with the targets.
    /// - Parameters:
    ///   - run: Reecho's pipeline on the corpus.
    ///   - comparisons: Other engines on the same corpus and machine.
    ///   - idle: Idle samples. Only samples labelled `Reecho.app` (optionally followed by a comma and
    ///     details) count. CPU and loaded memory use the first app sample with an engine.
    public static func checks(run: CorpusRun, comparisons: [CorpusRun], idle: [IdleSample]) -> [TargetCheck] {
        func ms(_ value: Double) -> String { "\(Int(value.rounded())) ms" }
        func percent(_ value: Double) -> String { "\((value * 1_000).rounded() / 10)%" }
        var checks: [TargetCheck] = []

        let latencyTarget = "\(ms(latencyP50Milliseconds)) / \(ms(latencyP95Milliseconds))"
        if let latency = run.warmLatency(audioSeconds: tenSecondUtterance) {
            let within = latency.p50 <= latencyP50Milliseconds && latency.p95 <= latencyP95Milliseconds
            checks.append(
                TargetCheck(
                    metric: "End of speech to text inserted, 10 s utterance, p50 / p95", target: latencyTarget,
                    measured: "\(ms(latency.p50)) / \(ms(latency.p95)) from the end of the recording to the formatted "
                        + "text, engine warm (\(latency.count) runs); the insertion leg is not in this number",
                    verdict: within ? .notMeasured : .notMet))
        } else {
            checks.append(
                TargetCheck(
                    metric: "End of speech to text inserted, 10 s utterance, p50 / p95", target: latencyTarget,
                    measured: "no recording of 8 to 12 s was run", verdict: .notMeasured))
        }

        let own = run.wordErrors()
        if let best = comparisons.min(by: { $0.wordErrors().rate < $1.wordErrors().rate }) {
            checks.append(
                TargetCheck(
                    metric: "Word error rate on our dictation set",
                    target: "at or below the best open-source app we measure",
                    measured: "\(percent(own.rate)) against \(percent(best.wordErrors().rate)) for \(best.engine)",
                    verdict: own.rate <= best.wordErrors().rate ? .met : .notMet))
        } else {
            checks.append(
                TargetCheck(
                    metric: "Word error rate on our dictation set",
                    target: "at or below the best open-source app we measure",
                    measured: "\(percent(own.rate)); no comparison run", verdict: .notMeasured))
        }

        checks.append(
            TargetCheck(
                metric: "Insertion success across the app matrix", target: "99.5%, with zero lost transcripts",
                measured: "not part of this suite; see testing/insertion-matrix", verdict: .notMeasured))

        let appSamples = idle.filter { $0.process == "Reecho.app" || $0.process.hasPrefix("Reecho.app,") }
        let loaded = appSamples.first { $0.engineLoaded }
        let bare = appSamples.first { !$0.engineLoaded }
        func memory(_ sample: IdleSample?, metric: String, target: String, limit: Double) -> TargetCheck {
            guard let sample else {
                return TargetCheck(
                    metric: metric, target: target, measured: "no Reecho.app sample", verdict: .notMeasured)
            }
            return TargetCheck(
                metric: metric, target: target,
                measured: "\(Int(sample.footprintMegabytes.rounded())) MB footprint (\(sample.process))",
                verdict: sample.footprintMegabytes <= limit ? .met : .notMet)
        }
        if let loaded {
            checks.append(
                TargetCheck(
                    metric: "Idle CPU", target: "under 1%",
                    measured: "\((loaded.cpuPercent * 100).rounded() / 100)% of one core over "
                        + "\(Int(loaded.seconds)) s (\(loaded.process))",
                    verdict: loaded.cpuPercent < idleCPUPercent ? .met : .notMet))
        } else {
            checks.append(
                TargetCheck(
                    metric: "Idle CPU", target: "under 1%", measured: "no Reecho.app sample", verdict: .notMeasured))
        }
        checks.append(
            memory(
                bare, metric: "Idle memory, app without a model", target: "under 40 MB",
                limit: idleMemoryWithoutModelMegabytes))
        checks.append(
            memory(
                loaded, metric: "Idle memory, default engine loaded",
                target: "size of the model files plus at most 60 MB (530 MB for Parakeet v3)",
                limit: idleMemoryEngineLoadedMegabytes))

        let silent = run.noSpeech.count
        let texts = run.textOnNoSpeech.count
        checks.append(
            TargetCheck(
                metric: "Empty or silent recording produces text", target: "never",
                measured: "\(texts) of \(silent) recordings without speech produced text",
                verdict: silent == 0 ? .notMeasured : (texts == 0 ? .met : .notMet)))
        return checks
    }
}

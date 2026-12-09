import Foundation
import ReechoCore
import ReechoEvals
import ReechoLlama

private actor CleanupProbe: CleanupProvider {
    let provider: LlamaCleanupProvider
    private(set) var attempts = 0

    init(model: URL) {
        provider = LlamaCleanupProvider(verifiedModel: { model })
    }

    func approves(original: String, candidate: String) async throws -> Bool {
        attempts += 1
        return try await provider.approves(original: original, candidate: candidate)
    }
}

private struct CleanupMetrics: Encodable {
    let corpusVersion: String
    let corpusRecordings: Int
    let annotatedFixtures: Int
    let modelAttempts: Int
    let guardPasses: Int
    let fallbacks: Int
    let namesRetained: Int
    let annotatedNames: Int
    let numbersRetained: Int
    let annotatedNumbers: Int
    let cleanupMilliseconds: LatencyStats?
    let attemptedCleanupMilliseconds: LatencyStats?
    let baselineFootprintBytes: UInt64
    let processLifetimePeakFootprintBytes: UInt64
}

func runCleanup(_ options: Options) async throws {
    let file = SummaryModelArtifact.file
    let manifest = ModelManifest(id: SummaryModelArtifact.id, files: [file])
    let store = ModelStore(
        directory: options.optional("models").map { URL(fileURLWithPath: $0) } ?? ModelStore.defaultDirectory,
        transport: URLSessionModelTransport(redirectDomains: []))
    guard let model = autoreleasepool(invoking: { store.verifiedFile(file, in: manifest) }) else {
        throw UsageError(description: "The verified Studio model is required. Install it in Reecho’s Models settings.")
    }
    let baseline = try CorpusRun.load(contentsOf: try options.url("run"))
    let fixtures: [(text: String, name: String, number: String)] = [
        ("Please send Saoirse the the full report with all 42 entries by Friday.", "Saoirse", "42"),
        ("Could you tell María José to send the the invoice for $19.95 again?", "María José", "$19.95"),
        ("Tell Kyoto staff to check the the packing list for ③ and ④ now.", "Kyoto", "③ and ④"),
        ("Sam said “check the the second listing” at 10:30 before leaving.", "Sam", "10:30"),
    ]
    let probe = CleanupProbe(model: model)
    let pipeline = try Pipeline([StageSlot(CleanupStage(provider: probe), isOptional: true)])
    let inputs =
        baseline.results.map { (text: $0.hypothesis, language: $0.language) }
        + fixtures.map { (text: $0.text, language: "en") }
    let before = try cleanupFootprint()
    var passed = 0
    var fallbacks = 0
    var names = 0
    var numbers = 0
    var samples: [Double] = []
    var attemptSamples: [Double] = []
    for (index, input) in inputs.enumerated() {
        let attemptsBefore = await probe.attempts
        let output = try await pipeline.run(PipelinePayload(text: input.text, language: input.language))
        let report = output.reports[0]
        let sample = milliseconds(report.duration)
        samples.append(sample)
        if await probe.attempts > attemptsBefore { attemptSamples.append(sample) }
        if !output.payload.text.utf8.elementsEqual(input.text.utf8) {
            passed += 1
        }
        if case .fellBack = report.outcome { fallbacks += 1 }
        if index >= baseline.results.count {
            let fixture = fixtures[index - baseline.results.count]
            if output.payload.text.range(of: fixture.name, options: .literal) != nil { names += 1 }
            if output.payload.text.range(of: fixture.number, options: .literal) != nil { numbers += 1 }
        }
    }
    let after = try cleanupFootprint()
    try printJSON(
        CleanupMetrics(
            corpusVersion: baseline.corpusVersion, corpusRecordings: baseline.results.count,
            annotatedFixtures: fixtures.count, modelAttempts: await probe.attempts, guardPasses: passed,
            fallbacks: fallbacks, namesRetained: names, annotatedNames: fixtures.count,
            numbersRetained: numbers, annotatedNumbers: fixtures.count, cleanupMilliseconds: LatencyStats(samples),
            attemptedCleanupMilliseconds: LatencyStats(attemptSamples),
            baselineFootprintBytes: before.current, processLifetimePeakFootprintBytes: after.peak))
}

private func cleanupFootprint() throws -> (current: UInt64, peak: UInt64) {
    var info = rusage_info_v4()
    let status = withUnsafeMutablePointer(to: &info) { pointer in
        pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
            proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0)
        }
    }
    guard status == 0 else { throw UsageError(description: "Cannot read cleanup process footprint") }
    return (info.ri_phys_footprint, info.ri_lifetime_max_phys_footprint)
}

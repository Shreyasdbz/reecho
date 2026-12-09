// main.swift
// The eval tool for the real Parakeet model on the versioned corpus
// (testing/corpus/manifest.json). It downloads the model on first use, so it
// is never run in CI. `scripts/run-evals.sh` drives it; see testing/README.md.
//
// Subcommands:
//   run     --manifest M --audio DIR --out run.json [--passes 4]   corpus through the dictation pipeline
//           [--profile fast|balanced|accurate] [--models DIR]     shared app model configuration, optional storage root
//   cold    --manifest M --audio DIR --recording ID                one recording in this new process, as JSON
//   idle    [--pid P --process NAME [--engine-loaded false]] [--settle 10] [--seconds 30]  idle CPU and memory
//   studio-live --audio FILE                  pace audio through Studio preview and measure latency and CPU
//   export  --manifest M --audio DIR --out DIR                     every recording as 16 kHz mono WAV
//   report  --manifest M --run run.json --machine TEXT --command TEXT [--compare other.json]...
//           [--cold cold.jsonl] [--idle idle.jsonl] [--note TEXT]... [--notes-file FILE]... [--out report.md]
//   vocabulary --audio DIR --sentences TSV --dictionary JSON --machine TEXT [--held-out VOICE,...]
//           [--ctc-dir DIR] [--note TEXT]... [--out report.md]      the personal dictionary (Vocabulary.swift)
//   snippets --audio DIR --sentences TSV [--out report.md]        spoken cues through the dictation graph
//   draft-notes [--models DIR]                grounded selection from synthetic meeting transcripts

import Foundation
import ReechoCore
import ReechoEvals
import ReechoParakeet

struct UsageError: Error, CustomStringConvertible {
    let description: String
}

/// One cold run: a new process that loads the engine and transcribes one recording.
struct ColdRun: Codable {
    let recording: String
    let audioSeconds: Double
    /// From having the finished recording in hand to the text: engine prepare plus the pipeline.
    let totalMilliseconds: Double
    let prepareMilliseconds: Double
    let installMilliseconds: Double
    let loadMilliseconds: Double
    let warmUpMilliseconds: Double
    let pipelineMilliseconds: Double
}

struct Options {
    let command: String
    private var values: [String: [String]] = [:]

    init(_ arguments: [String]) throws {
        var arguments = arguments
        guard !arguments.isEmpty else {
            throw UsageError(
                description:
                    "usage: reecho-eval run|cold|idle|studio-live|export|report|vocabulary|snippets|cleanup|draft-notes [options]"
            )
        }
        command = arguments.removeFirst()
        while !arguments.isEmpty {
            let name = arguments.removeFirst()
            guard name.hasPrefix("--"), !arguments.isEmpty else {
                throw UsageError(description: "\(name) needs a value")
            }
            values[name, default: []].append(arguments.removeFirst())
        }
    }

    func all(_ name: String) -> [String] { values["--" + name] ?? [] }
    func optional(_ name: String) -> String? { all(name).last }
    func required(_ name: String) throws -> String {
        guard let value = optional(name) else { throw UsageError(description: "--\(name) is required") }
        return value
    }
    func number(_ name: String, default fallback: Double) -> Double { optional(name).flatMap(Double.init) ?? fallback }
    func url(_ name: String) throws -> URL { URL(fileURLWithPath: try required(name)) }
}

func milliseconds(_ duration: Duration) -> Double {
    Double(duration.components.seconds) * 1_000 + Double(duration.components.attoseconds) / 1e15
}

func log(_ text: String) { FileHandle.standardError.write(Data((text + "\n").utf8)) }

func printJSON<T: Encodable>(_ value: T) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    print(String(decoding: try encoder.encode(value), as: UTF8.self))
}

func jsonLines<T: Decodable>(_ type: T.Type, at path: String?) throws -> [T] {
    guard let path else { return [] }
    return try String(contentsOfFile: path, encoding: .utf8).split(whereSeparator: \.isNewline).map {
        try JSONDecoder().decode(type, from: Data($0.utf8))
    }
}

/// The manifest and a loader that reads its fetched files from `--audio`, each file once.
func corpus(_ options: Options, only recording: String? = nil) throws -> [CorpusEval.Item] {
    var manifest = try CorpusManifest.load(contentsOf: try options.url("manifest"))
    let problems = manifest.problems()
    guard problems.isEmpty else { throw UsageError(description: problems.joined(separator: "\n")) }
    if let recording {
        manifest = CorpusManifest(
            version: manifest.version, files: manifest.files,
            recordings: manifest.recordings.filter { $0.id == recording })
        guard !manifest.recordings.isEmpty else { throw UsageError(description: "no recording \(recording)") }
    }
    let directory = try options.url("audio")
    let names = Dictionary(uniqueKeysWithValues: manifest.files.map { ($0.id, $0.fileName) })
    var cache: [String: PipelinePayload] = [:]
    return try CorpusEval.items(manifest: manifest) { id in
        if let cached = cache[id] { return cached }
        guard let name = names[id] else { throw UsageError(description: "no file \(id)") }
        let payload = try PCMBuffer.load(contentsOf: directory.appendingPathComponent(name))
        cache[id] = payload
        return payload
    }
}

func makeEngine() -> ParakeetEngine {
    ParakeetEngine { progress in
        guard case .downloading = progress.phase, progress.fraction >= 1 else { return }
        log("model downloaded")
    }
}

func runCorpus(_ options: Options) async throws {
    let items = try corpus(options)
    let manifest = try CorpusManifest.load(contentsOf: try options.url("manifest"))
    let name = options.optional("profile") ?? "balanced"
    guard let profile = SpeechProfile(rawValue: name) else { throw UsageError(description: "Unknown profile: \(name)") }
    let store = ModelStore(
        directory: options.optional("models").map { URL(fileURLWithPath: $0) } ?? ModelStore.defaultDirectory,
        transport: URLSessionModelTransport(redirectDomains: ParakeetModel.redirectDomains))
    let engine = profile.makeEngine(store: store)
    try await engine.prepare()
    log("engine ready; running \(items.count) recordings")
    let run = try await CorpusEval.run(
        pipeline: try Pipeline(Pipeline.dictation(engine: engine)), engine: engine.id,
        corpusVersion: manifest.version, items: items, passes: Int(options.number("passes", default: 4)))
    try run.write(to: try options.url("out"))
}

func runCold(_ options: Options) async throws {
    let item = try corpus(options, only: try options.required("recording"))[0]
    let engine = makeEngine()
    let clock = ContinuousClock()
    let start = clock.now
    try await engine.prepare()
    let prepared = clock.now
    let result = try await Pipeline(Pipeline.dictation(engine: engine)).run(item.payload)
    let end = clock.now
    guard let timings = await engine.loadTimings else { throw UsageError(description: "engine has no load timings") }
    try printJSON(
        ColdRun(
            recording: item.recording.id, audioSeconds: item.payload.duration,
            totalMilliseconds: milliseconds(start.duration(to: end)),
            prepareMilliseconds: milliseconds(start.duration(to: prepared)),
            installMilliseconds: milliseconds(timings.install), loadMilliseconds: milliseconds(timings.load),
            warmUpMilliseconds: milliseconds(timings.warmUp),
            pipelineMilliseconds: result.reports.reduce(0) { $0 + milliseconds($1.duration) }))
}

/// CPU time in seconds and physical footprint in bytes of a process, from the kernel's accounting.
func usage(of pid: pid_t) throws -> (cpuSeconds: Double, footprint: UInt64) {
    var info = rusage_info_v4()
    let status = withUnsafeMutablePointer(to: &info) { pointer in
        pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
    }
    guard status == 0 else { throw UsageError(description: "cannot read the resource usage of process \(pid)") }
    var timebase = mach_timebase_info_data_t()
    mach_timebase_info(&timebase)
    let ticks = Double(info.ri_user_time + info.ri_system_time)
    return (ticks * Double(timebase.numer) / Double(timebase.denom) / 1e9, info.ri_phys_footprint)
}

func runIdle(_ options: Options) async throws {
    var pid = getpid()
    var process = "reecho-eval, release build, Parakeet loaded after one transcription"
    var engine: ParakeetEngine?
    if let other = options.optional("pid").flatMap(Int32.init) {
        pid = other
        process = try options.required("process")
    } else {
        let loaded = makeEngine()
        try await loaded.prepare()
        _ = try await loaded.transcribe(SyntheticAudio.noise(rmsDecibels: -30, count: 160_000))
        engine = loaded
    }
    try await Task.sleep(for: .seconds(options.number("settle", default: 10)))
    let seconds = options.number("seconds", default: 30)
    let clock = ContinuousClock()
    let before = try usage(of: pid)
    let start = clock.now
    try await Task.sleep(for: .seconds(seconds))
    let after = try usage(of: pid)
    let elapsed = milliseconds(start.duration(to: clock.now)) / 1_000
    try printJSON(
        IdleSample(
            process: process, seconds: elapsed, cpuPercent: (after.cpuSeconds - before.cpuSeconds) / elapsed * 100,
            footprintMegabytes: Double(after.footprint) / 1_048_576,
            engineLoaded: options.optional("engine-loaded") != "false"))
    if let engine { await engine.unload() }
}

/// 16-bit mono WAV data for `samples`.
func wav(_ samples: [Float], sampleRate: Int) -> Data {
    var data = Data()
    func append<T: FixedWidthInteger>(_ value: T) {
        withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
    }
    let bytes = UInt32(samples.count * 2)
    data.append(contentsOf: Array("RIFF".utf8))
    append(36 + bytes)
    data.append(contentsOf: Array("WAVEfmt ".utf8))
    append(UInt32(16))
    append(UInt16(1))
    append(UInt16(1))
    append(UInt32(sampleRate))
    append(UInt32(sampleRate * 2))
    append(UInt16(2))
    append(UInt16(16))
    data.append(contentsOf: Array("data".utf8))
    append(bytes)
    for sample in samples { append(Int16(max(-1, min(1, sample)) * 32_767)) }
    return data
}

func runExport(_ options: Options) throws {
    let out = try options.url("out")
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    let rate = Resampler.engineSampleRate
    for item in try corpus(options) {
        let samples = Resampler.resample(item.payload.samples, from: item.payload.sampleRate, to: rate)
        try wav(samples, sampleRate: Int(rate)).write(to: out.appendingPathComponent("\(item.recording.id).wav"))
    }
}

func runReport(_ options: Options) throws {
    let cold = try jsonLines(ColdRun.self, at: options.optional("cold"))
    var notes = options.all("note")
    for path in options.all("notes-file") {
        let text = try String(contentsOf: URL(fileURLWithPath: path), encoding: .utf8)
        notes += text.split(separator: "\n").map(String.init)
    }
    if !cold.isEmpty {
        func median(_ values: [Double]) -> Double { LatencyStats.percentile(0.5, of: values.sorted()) }
        func ms(_ value: Double) -> String { "\((value * 10).rounded() / 10) ms" }
        notes.append(
            "Engine prepare, median of \(cold.count) new processes: install (verify files) "
                + "\(ms(median(cold.map(\.installMilliseconds)))), load Core ML models "
                + "\(ms(median(cold.map(\.loadMilliseconds)))), warm-up inference "
                + "\(ms(median(cold.map(\.warmUpMilliseconds)))).")
    }
    let report = BaselineReport(
        machine: try options.required("machine"), command: try options.required("command"), notes: notes,
        manifest: try CorpusManifest.load(contentsOf: try options.url("manifest")),
        run: try CorpusRun.load(contentsOf: try options.url("run")),
        comparisons: try options.all("compare").map { try CorpusRun.load(contentsOf: URL(fileURLWithPath: $0)) },
        coldMilliseconds: cold.map(\.totalMilliseconds), prepareMilliseconds: cold.map(\.prepareMilliseconds),
        idle: try jsonLines(IdleSample.self, at: options.optional("idle")))
    if let out = options.optional("out") {
        try report.markdown.write(toFile: out, atomically: true, encoding: .utf8)
    } else {
        print(report.markdown)
    }
}

do {
    let options = try Options(Array(CommandLine.arguments.dropFirst()))
    switch options.command {
    case "run": try await runCorpus(options)
    case "cold": try await runCold(options)
    case "idle": try await runIdle(options)
    case "studio-live": try await runStudioLive(options)
    case "export": try runExport(options)
    case "report": try runReport(options)
    case "vocabulary": try await runVocabulary(options)
    case "snippets": try await runSnippets(options)
    case "cleanup": try await runCleanup(options)
    case "draft-notes": try await runDraftNotes(options)
    default: throw UsageError(description: "unknown subcommand \(options.command)")
    }
} catch {
    log("error: \(error)")
    exit(1)
}

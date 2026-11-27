// main.swift
// Opt-in eval of the real Parakeet model on a folder of recordings. Downloads
// the model on first use, so it is never run in CI.
//
// Usage: reecho-parakeet-eval <corpus-dir> --machine "<description>" [--passes 3] [--note "<text>"]... [--out report.md]
// The corpus directory holds audio files and `references.tsv`, one `file<TAB>spoken text` per line
// (empty text for a recording without speech).

import Foundation
import ReechoCore
import ReechoEvals
import ReechoParakeet

struct UsageError: Error, CustomStringConvertible {
    let description: String
}

func milliseconds(_ duration: Duration) -> String {
    let value = Double(duration.components.seconds) * 1_000 + Double(duration.components.attoseconds) / 1e15
    return "\((value * 10).rounded() / 10) ms"
}

func run() async throws {
    var arguments = Array(CommandLine.arguments.dropFirst())
    var options: [String: [String]] = [:]
    var positional: [String] = []
    while !arguments.isEmpty {
        let argument = arguments.removeFirst()
        guard argument.hasPrefix("--") else {
            positional.append(argument)
            continue
        }
        guard !arguments.isEmpty else { throw UsageError(description: "\(argument) needs a value") }
        options[argument, default: []].append(arguments.removeFirst())
    }
    guard let corpusPath = positional.first, let machine = options["--machine"]?.last else {
        throw UsageError(description: "usage: reecho-parakeet-eval <corpus-dir> --machine \"<description>\"")
    }
    let corpus = URL(fileURLWithPath: corpusPath, isDirectory: true)
    let references = try String(contentsOf: corpus.appendingPathComponent("references.tsv"), encoding: .utf8)
    let cases = try references.split(whereSeparator: \.isNewline).map { line in
        let fields = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
        let name = String(fields[0])
        return TranscriptionCase(
            name: name, recording: try PCMBuffer.load(contentsOf: corpus.appendingPathComponent(name)),
            reference: fields.count > 1 ? String(fields[1]) : "")
    }

    let engine = ParakeetEngine { progress in
        guard case .downloading = progress.phase else { return }
        FileHandle.standardError.write(Data("\rdownloading model \(Int(progress.fraction * 100))%".utf8))
    }
    let clock = ContinuousClock()
    let start = clock.now
    try await engine.prepare()
    let prepare = start.duration(to: clock.now)
    var notes = options["--note"] ?? []
    if let timings = await engine.loadTimings {
        notes.append(
            "Engine prepare split: install (verify files, download what is missing) \(milliseconds(timings.install)), "
                + "load Core ML models \(milliseconds(timings.load)), warm-up inference \(milliseconds(timings.warmUp))."
        )
    }
    let pipeline = try Pipeline(Pipeline.dictation(engine: engine))
    let results = try await TranscriptionEval.run(
        pipeline: pipeline, cases: cases, passes: Int(options["--passes"]?.last ?? "") ?? 3)
    let report = TranscriptionReport(
        engineID: engine.id, machine: machine, notes: notes, prepareDuration: prepare, results: results)
    if let out = options["--out"]?.last {
        try report.markdown.write(toFile: out, atomically: true, encoding: .utf8)
    }
    print(report.markdown)
}

do {
    try await run()
} catch {
    FileHandle.standardError.write(Data("error: \(error)\n".utf8))
    exit(1)
}

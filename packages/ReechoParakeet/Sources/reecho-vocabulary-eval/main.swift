// main.swift
// Opt-in eval of the personal dictionary on the real Parakeet model. Runs the
// same recordings without a dictionary, with a plain word list, and with the
// list plus its sounds-like spellings, and reports hard-term recall and false
// flips for each. Downloads the speech model on first use, so it is never run
// in CI.
//
// Usage: reecho-vocabulary-eval <audio-dir> --sentences sentences.tsv --dictionary dictionary.json
//            --machine "<description>" [--held-out Karen,Moira] [--ctc-dir <dir>] [--note "<text>"]... [--out report.md]
// The audio directory holds `<sentence id>-<voice>.<ext>` files (scripts/make-vocabulary-corpus.py).
// `--ctc-dir` adds an arm that runs FluidAudio's CTC vocabulary rescoring with a Parakeet CTC 110M
// model the caller has already put in that directory; this tool never downloads it (ADR 0007).

import Foundation
import ReechoCore
import ReechoEvals
import ReechoParakeet

struct UsageError: Error, CustomStringConvertible {
    let description: String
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
    guard let audioPath = positional.first, let machine = options["--machine"]?.last,
        let sentencesPath = options["--sentences"]?.last, let dictionaryPath = options["--dictionary"]?.last
    else {
        throw UsageError(
            description: "usage: reecho-vocabulary-eval <audio-dir> --sentences <tsv> --dictionary <json> "
                + "--machine \"<description>\"")
    }
    let audio = URL(fileURLWithPath: audioPath, isDirectory: true)
    let entries = try DictionaryTransfer.parse(Data(contentsOf: URL(fileURLWithPath: dictionaryPath)))
    let written = entries.map(\.written)

    var references: [String: String] = [:]
    for line in try String(contentsOfFile: sentencesPath, encoding: .utf8).split(whereSeparator: \.isNewline) {
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
        guard fields.count >= 4 else { continue }
        references[String(fields[0])] = String(fields[3])
    }
    let files = try FileManager.default.contentsOfDirectory(atPath: audio.path).sorted()
    let cases = try files.compactMap { file -> VocabularyCase? in
        guard let reference = references[String(file.prefix { $0 != "-" })] else { return nil }
        return VocabularyCase(
            name: file, recording: try PCMBuffer.load(contentsOf: audio.appendingPathComponent(file)),
            reference: reference, dictionary: written)
    }
    guard !cases.isEmpty else { throw UsageError(description: "no recording in \(audioPath) matches a sentence") }

    let engine = ParakeetEngine { progress in
        guard case .downloading = progress.phase else { return }
        FileHandle.standardError.write(Data("\rdownloading model \(Int(progress.fraction * 100))%".utf8))
    }
    try await engine.prepare()

    let plain = InMemoryDictionaryStore(entries.map { DictionaryEntry(term: $0.term, replacement: $0.replacement) })
    let full = InMemoryDictionaryStore(entries)
    var arms = [
        try await VocabularyEval.run(
            name: "No dictionary", detail: "The default graph without a vocabulary stage.",
            pipeline: Pipeline(Pipeline.dictation(engine: engine)), cases: cases, dictionary: written),
        try await VocabularyEval.run(
            name: "Plain list",
            detail: "The vocabulary stage with the \(entries.count) terms only, no sounds-like spellings.",
            pipeline: Pipeline(Pipeline.dictation(engine: engine, vocabulary: plain)), cases: cases,
            dictionary: written, timedStageID: VocabularyStage.stageID),
        try await VocabularyEval.run(
            name: "List + sounds-like",
            detail: "The vocabulary stage with the terms and the "
                + "\(entries.reduce(0) { $0 + $1.aliases.count }) sounds-like spellings of the corpus dictionary. "
                + "This is what the app runs.",
            pipeline: Pipeline(Pipeline.dictation(engine: engine, vocabulary: full)), cases: cases,
            dictionary: written, timedStageID: VocabularyStage.stageID),
    ]
    if let directory = options["--ctc-dir"]?.last {
        arms.append(
            try await ctcRescoringArm(
                modelDirectory: URL(fileURLWithPath: directory, isDirectory: true), entries: entries, cases: cases))
    }

    var subsets: [(title: String, arms: [VocabularyArm])] = []
    let heldOut = (options["--held-out"]?.last ?? "").split(separator: ",").map(String.init)
    if !heldOut.isEmpty {
        func isHeldOut(_ result: VocabularyCaseResult) -> Bool {
            heldOut.contains { result.name.contains("-\($0).") }
        }
        subsets = [
            ("Voices the sounds-like spellings were written from", arms.map { $0.subset { !isHeldOut($0) } }),
            ("Held-out voices: \(heldOut.joined(separator: ", "))", arms.map { $0.subset(where: isHeldOut) }),
        ]
    }
    let report = VocabularyReport(
        engineID: engine.id, machine: machine, notes: options["--note"] ?? [], arms: arms, subsets: subsets)
    // The arm the app runs is compared with the baseline: a stage that changes nothing is an error.
    try VocabularyReport(engineID: engine.id, machine: machine, arms: [arms[0], arms[2]]).verifyDictionaryHasEffect()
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

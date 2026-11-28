// Vocabulary.swift
// The `vocabulary` subcommand: the personal dictionary on the real Parakeet
// model. Runs the same recordings without a dictionary, with a plain word
// list, and with the list plus its sounds-like spellings, and reports
// hard-term recall and false flips for each. `scripts/run-vocabulary-eval.sh`
// drives it; the text is in testing/corpus/vocabulary.
//
// `--ctc-dir` adds an arm that runs FluidAudio's CTC vocabulary rescoring with a Parakeet CTC 110M
// model the caller has already put in that directory; this tool never downloads it (ADR 0007).

import Foundation
import ReechoCore
import ReechoEvals
import ReechoParakeet

/// The recordings in `--audio` named `<sentence id>-<voice>.<ext>`, with the reference of their sentence.
func vocabularyCases(_ options: Options, dictionary: [String]) throws -> [VocabularyCase] {
    var references: [String: String] = [:]
    let sentences = try String(contentsOf: try options.url("sentences"), encoding: .utf8)
    for line in sentences.split(whereSeparator: \.isNewline) {
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
        guard fields.count >= 4 else { continue }
        references[String(fields[0])] = String(fields[3])
    }
    let audio = try options.url("audio")
    let cases = try FileManager.default.contentsOfDirectory(atPath: audio.path).sorted().compactMap {
        file -> VocabularyCase? in
        guard let reference = references[String(file.prefix { $0 != "-" })] else { return nil }
        return VocabularyCase(
            name: file, recording: try PCMBuffer.load(contentsOf: audio.appendingPathComponent(file)),
            reference: reference, dictionary: dictionary)
    }
    guard !cases.isEmpty else { throw UsageError(description: "no recording in \(audio.path) matches a sentence") }
    return cases
}

func runVocabulary(_ options: Options) async throws {
    let machine = try options.required("machine")
    let entries = try DictionaryTransfer.parse(Data(contentsOf: try options.url("dictionary")))
    let written = entries.map(\.written)
    let cases = try vocabularyCases(options, dictionary: written)
    let engine = makeEngine()
    try await engine.prepare()
    log("engine ready; running \(cases.count) recordings")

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
    if let directory = options.optional("ctc-dir") {
        arms.append(
            try await ctcRescoringArm(
                modelDirectory: URL(fileURLWithPath: directory, isDirectory: true), entries: entries, cases: cases))
    }

    var subsets: [(title: String, arms: [VocabularyArm])] = []
    let heldOut = (options.optional("held-out") ?? "").split(separator: ",").map(String.init)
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
        engineID: engine.id, machine: machine, notes: options.all("note"), arms: arms, subsets: subsets)
    // The arm the app runs is compared with the baseline: a stage that changes nothing is an error.
    try VocabularyReport(engineID: engine.id, machine: machine, arms: [arms[0], arms[2]]).verifyDictionaryHasEffect()
    if let out = options.optional("out") {
        try report.markdown.write(toFile: out, atomically: true, encoding: .utf8)
    } else {
        print(report.markdown)
    }
}

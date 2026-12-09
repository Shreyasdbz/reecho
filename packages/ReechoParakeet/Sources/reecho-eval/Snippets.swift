// Snippets.swift
// Scores spoken cues and near misses through recognition and the dictation graph.

import Foundation
import ReechoCore

func runSnippets(_ options: Options) async throws {
    let audio = try options.url("audio")
    let sentences = try String(contentsOf: options.url("sentences"), encoding: .utf8)
    let files = try FileManager.default.contentsOfDirectory(atPath: audio.path).sorted()
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let snippet = SpokenSnippet(name: "email signature", text: "  Best wishes,\nAvery")
    let store = SpokenSnippetStore(url: folder.appendingPathComponent("snippets.json"))
    try store.save([snippet])
    let engine = makeEngine()
    try await engine.prepare()
    let pipeline = try Pipeline(Pipeline.dictation(engine: engine, snippets: store))
    var cues = 0
    var misses = 0
    var nearMisses = 0
    var falseExpansions = 0
    var rows = ""
    for line in sentences.split(whereSeparator: \.isNewline) {
        let fields = line.split(separator: "\t")
        guard fields.count == 3, fields[1] == "cue" || fields[1] == "near-miss" else {
            throw UsageError(description: "expected case ID, cue or near-miss, and spoken text: \(line)")
        }
        let recordings = files.filter { $0.hasPrefix("\(fields[0])-") && $0.hasSuffix(".aiff") }
        guard !recordings.isEmpty else { throw UsageError(description: "no audio for \(fields[0])") }
        let expectsExpansion = fields[1] == "cue"
        for recording in recordings {
            let result = try await pipeline.run(PCMBuffer.load(contentsOf: audio.appendingPathComponent(recording)))
            guard
                result.reports.first(where: { $0.stageID == DictationPipelineStep.snippets.id })?.outcome == .completed
            else { throw UsageError(description: "snippet stage did not complete for \(recording)") }
            let expanded = result.payload.text == snippet.text
            if expectsExpansion {
                cues += 1
                if !expanded { misses += 1 }
            } else {
                nearMisses += 1
                if expanded { falseExpansions += 1 }
            }
            let output = expanded ? "Exact snippet" : result.payload.text
            rows += "| \(recording) | \(fields[1]) | \(output.replacingOccurrences(of: "|", with: "\\|")) |\n"
        }
    }
    guard cues > 0, nearMisses > 0 else { throw UsageError(description: "both case classes are required") }
    let report = """
        # Spoken snippets: audio evaluation

        Engine: `\(engine.id)`. Synthesized macOS `say` audio; default dictation graph with one
        saved multiline snippet. This checks recognition and exact pipeline output, not
        live microphone performance, destination insertion, or History recovery.

        - Exact cue expansions: \(cues - misses)/\(cues)
        - Accidental expansions on near misses: \(falseExpansions)/\(nearMisses)

        | Recording | Expected class | Output |
        | --- | --- | --- |
        \(rows)
        """
    if let out = options.optional("out") {
        try report.write(toFile: out, atomically: true, encoding: .utf8)
    } else {
        print(report)
    }
    guard misses == 0, falseExpansions == 0 else { throw UsageError(description: "snippet audio regression") }
}

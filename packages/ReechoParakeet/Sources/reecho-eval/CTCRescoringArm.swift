// CTCRescoringArm.swift
// The comparison arm of the vocabulary eval: FluidAudio 0.15.5's own custom
// vocabulary path (CTC keyword spotting with a second model, then rescoring of
// the TDT transcript). Reecho does not ship this path; the arm exists so the
// measurement behind ADR 0007 can be repeated. It loads both models from disk
// and never downloads the CTC model.

import CoreML
import FluidAudio
import Foundation
import ReechoCore
import ReechoEvals
import ReechoParakeet

/// Runs the recordings through Parakeet TDT and FluidAudio's CTC vocabulary rescoring.
/// - Parameter modelDirectory: A directory holding the Parakeet CTC 110M Core ML model
///   (`MelSpectrogram.mlmodelc`, `AudioEncoder.mlmodelc`, `vocab.json`, `tokenizer.json`).
func ctcRescoringArm(modelDirectory: URL, entries: [DictionaryEntry], cases: [VocabularyCase]) async throws
    -> VocabularyArm
{
    let store = ModelStore(
        directory: ModelStore.defaultDirectory,
        transport: URLSessionModelTransport(redirectDomains: ParakeetModel.redirectDomains))
    let directory = try await store.install(ParakeetModel.manifest, onProgress: { _ in })
    func model(_ name: String, _ units: MLComputeUnits) throws -> MLModel {
        let configuration = MLModelConfiguration()
        configuration.computeUnits = units
        return try MLModel(
            contentsOf: directory.appendingPathComponent("\(name).mlmodelc"), configuration: configuration)
    }
    let tokens = try JSONDecoder().decode(
        [String: String].self, from: Data(contentsOf: directory.appendingPathComponent("parakeet_vocab.json")))
    var vocabulary: [Int: String] = [:]
    for (key, token) in tokens {
        if let index = Int(key) { vocabulary[index] = token }
    }
    let configuration = MLModelConfiguration()
    configuration.computeUnits = .cpuAndNeuralEngine
    let manager = AsrManager(
        models: AsrModels(
            encoder: try model("Encoder", .cpuAndNeuralEngine), preprocessor: try model("Preprocessor", .cpuOnly),
            decoder: try model("Decoder", .cpuAndNeuralEngine),
            joint: try model("JointDecisionv3", .cpuAndNeuralEngine),
            configuration: configuration, vocabulary: vocabulary, version: .v3))

    let ctc = try await CtcModels.loadDirect(from: modelDirectory)
    let spotter = CtcKeywordSpotter(models: ctc, blankId: ctc.vocabulary.count)
    let tokenizer = try await CtcTokenizer.load(from: modelDirectory)
    let terms = entries.map {
        CustomVocabularyTerm(
            text: $0.written, weight: nil, aliases: $0.aliases.isEmpty ? nil : $0.aliases, tokenIds: nil,
            ctcTokenIds: tokenizer.encode($0.written))
    }
    let context = CustomVocabularyContext(terms: terms)
    let rescorer = try await VocabularyRescorer.create(
        spotter: spotter, vocabulary: context, config: .default, ctcModelDirectory: modelDirectory)
    let settings = ContextBiasingConstants.rescorerConfig(forVocabSize: terms.count)

    let written = entries.map(\.written)
    let formatter = RuleFormatter()
    let clock = ContinuousClock()
    var results: [VocabularyCaseResult] = []
    var times: [Double] = []
    for item in cases {
        let samples = Resampler.resample(item.recording.samples, from: item.recording.sampleRate, to: 16_000)
        var state = TdtDecoderState.make()
        let transcript = try await manager.transcribe(samples, decoderState: &state)
        let start = clock.now
        let spotted = try await spotter.spotKeywordsWithLogProbs(
            audioSamples: samples, customVocabulary: context, minScore: nil)
        let rescored = rescorer.ctcTokenRescore(
            transcript: transcript.text, tokenTimings: transcript.tokenTimings ?? [], logProbs: spotted.logProbs,
            frameDuration: spotted.frameDuration, cbw: settings.cbw, marginSeconds: 0.5,
            minSimilarity: settings.minSimilarity)
        let elapsed = start.duration(to: clock.now)
        times.append(
            Double(elapsed.components.seconds) * 1_000 + Double(elapsed.components.attoseconds) / 1e15)
        results.append(
            VocabularyCaseResult(
                name: item.name, reference: item.reference, hypothesis: formatter.format(rescored.text),
                isDistractor: item.isDistractor, dictionary: written))
    }
    return VocabularyArm(
        name: "FluidAudio CTC rescoring (not shipped)",
        detail: "FluidAudio 0.15.5 `VocabularyRescorer` with its default settings and the Parakeet CTC 110M model, "
            + "on the raw Parakeet TDT transcript without edge trimming. Needs a second model of about 100 MB.",
        results: results, medianMilliseconds: VocabularyEval.median(times))
}

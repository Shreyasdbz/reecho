// CorpusTests.swift
// The corpus manifest, the audio derived from it, the corpus run with a
// scripted engine, and the scoring, all without audio files or a model.

import Foundation
import ReechoCore
import Testing

@testable import ReechoEvals

/// Answers with the transcript registered for the number of samples it is given.
private struct CountEngine: Stage {
    let id = "speech-engine"
    let transcripts: [Int: String]
    func process(_ payload: PipelinePayload) async throws -> PipelinePayload {
        var payload = payload
        payload.text = transcripts[payload.samples.count] ?? ""
        return payload
    }
}

private func audio(_ kind: CorpusManifest.Audio.Kind, _ change: (inout CorpusManifest.Audio) -> Void = { _ in })
    -> CorpusManifest.Audio
{
    var audio = CorpusManifest.Audio(kind: kind)
    change(&audio)
    return audio
}

private let json = """
    {
      "version": "1.0.0", "description": "test",
      "sources": [{"id": "s", "name": "S", "homepage": "https://e.org", "licence": "CC0",
                   "licenceURL": "https://e.org/l", "attribution": "A"}],
      "files": [
        {"id": "a", "source": "s", "format": "flac", "bytes": 3,
         "sha256": "0000000000000000000000000000000000000000000000000000000000000000", "url": "https://e.org/a"},
        {"id": "b", "source": "s", "format": "wav", "bytes": 3,
         "sha256": "0000000000000000000000000000000000000000000000000000000000000000",
         "archive": "https://e.org/x.tar.gz", "member": "b.wav"}
      ],
      "recordings": [
        {"id": "one", "audio": {"kind": "file", "file": "a"}, "language": "en", "reference": "hello there",
         "tags": ["clean-read"]},
        {"id": "two", "audio": {"kind": "mix", "speech": "a", "noise": "b", "snrDB": 10}, "language": "fr",
         "reference": "bonjour", "tags": ["noisy", "clean-read"], "notes": "n"},
        {"id": "quiet", "audio": {"kind": "silence", "duration": 1}, "language": "en", "reference": "",
         "tags": ["no-speech"]}
      ]
    }
    """

@Suite struct CorpusManifestTests {
    private func manifest() throws -> CorpusManifest {
        try JSONDecoder().decode(CorpusManifest.self, from: Data(json.utf8))
    }

    @Test func loadsFromDiskAndIsSound() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        try Data(json.utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let manifest = try CorpusManifest.load(contentsOf: url)
        #expect(manifest == (try self.manifest()))
        #expect(manifest.problems().isEmpty)
        #expect(manifest.tags == ["clean-read", "noisy", "no-speech"])
        #expect(manifest.files[0].fileName == "a.flac")
        #expect(manifest.recordings[1].audio.fileIDs == ["a", "b"])
    }

    @Test func reportsEveryKindOfProblem() {
        let source = CorpusManifest.Source(
            id: "s", name: "S", homepage: "h", licence: "", licenceURL: "", attribution: "")
        let file = CorpusManifest.File(id: "a", source: "other", format: "wav", bytes: 1, sha256: "xyz")
        let manifest = CorpusManifest(
            version: "1", sources: [source], files: [file, file],
            recordings: [
                .init(id: "r", audio: audio(.file) { $0.file = "missing" }, reference: "", tags: []),
                .init(id: "r", audio: audio(.silence), reference: "words", tags: ["no-speech"]),
            ])
        let problems = manifest.problems()
        #expect(problems.contains("file ids are not unique"))
        #expect(problems.contains("recording ids are not unique"))
        #expect(problems.contains("source s has no licence, licence URL or attribution"))
        #expect(problems.contains("file a names an unknown source"))
        #expect(problems.contains("file a has no SHA-256"))
        #expect(problems.contains("file a has no location"))
        #expect(problems.contains("recording r has no tags"))
        #expect(problems.contains("recording r names an unknown file missing"))
        #expect(problems.count { $0.contains("go together") } == 2)
    }
}

@Suite struct CorpusAudioTests {
    private let files: [String: PipelinePayload] = [
        "speech": PipelinePayload(samples: [Float](repeating: 0.5, count: 16_000), sampleRate: 16_000),
        "noise": PipelinePayload(samples: [Float](repeating: 0.1, count: 8_000), sampleRate: 16_000),
        "slow": PipelinePayload(samples: [Float](repeating: 0.1, count: 8_000), sampleRate: 8_000),
    ]

    private func build(_ audio: CorpusManifest.Audio, language: String = "en") throws -> PipelinePayload {
        try CorpusAudio.payload(
            for: .init(id: "r", audio: audio, language: language, reference: "x", tags: ["t"])
        ) { files[$0] ?? PipelinePayload(samples: []) }
    }

    @Test func fileIsWholeOrClipped() throws {
        #expect(try build(audio(.file) { $0.file = "speech" }, language: "de").samples.count == 16_000)
        #expect(try build(audio(.file) { $0.file = "speech" }, language: "de").language == "de")
        let clipped = try build(
            audio(.file) {
                $0.file = "speech"
                $0.start = 0.5
                $0.duration = 0.25
            })
        #expect(clipped.samples.count == 4_000)
        #expect(CorpusAudio.clip([1, 2, 3], rate: 1, start: 2, duration: 5) == [3])
        #expect(CorpusAudio.clip([1, 2, 3], rate: 1, start: 9, duration: nil).isEmpty)
    }

    @Test func gainScalesSamples() throws {
        let quiet = try build(
            audio(.gain) {
                $0.file = "speech"
                $0.gainDB = -20
            })
        #expect(abs(quiet.samples[0] - 0.05) < 0.0001)
    }

    @Test func mixReachesTheRequestedSignalToNoiseRatio() throws {
        let mixed = try build(
            audio(.mix) {
                $0.speech = "speech"
                $0.noise = "noise"
                $0.snrDB = 20
                $0.noiseOffset = 0.25
            })
        #expect(mixed.samples.count == 16_000)
        #expect(abs(mixed.samples[0] - 0.55) < 0.0001)
        #expect(abs(mixed.samples[15_999] - 0.55) < 0.0001)
        let resampled = try build(
            audio(.mix) {
                $0.speech = "speech"
                $0.noise = "slow"
                $0.snrDB = 20
            })
        #expect(resampled.sampleRate == 16_000)
    }

    @Test func mixNeverClipsAndToleratesSilentNoise() {
        let loud = CorpusAudio.mix(speech: [0.9, -0.9], noise: [0.9, -0.9], snrDecibels: 0)
        #expect(loud.allSatisfy { abs($0) <= 1 })
        #expect(CorpusAudio.mix(speech: [0.5], noise: [0, 0], snrDecibels: 0) == [0.5])
        #expect(CorpusAudio.mix(speech: [], noise: [0.1], snrDecibels: 0).isEmpty)
        #expect(CorpusAudio.rms([]) == 0)
    }

    @Test func concatenateJoinsWithSilence() throws {
        let joined = try build(
            audio(.concatenate) {
                $0.files = ["speech", "noise"]
                $0.gap = 0.5
            })
        #expect(joined.samples.count == 32_000)
        #expect(joined.samples[20_000] == 0)
        #expect(try build(audio(.concatenate) { $0.files = [] }).samples.isEmpty)
        #expect(throws: CorpusAudioError.sampleRateMismatch(recording: "r")) {
            try build(audio(.concatenate) { $0.files = ["speech", "slow"] })
        }
    }

    @Test func generatedAudioIsDeterministic() throws {
        let silence = try build(audio(.silence) { $0.duration = 2 })
        #expect(silence.samples == [Float](repeating: 0, count: 32_000))
        let noise = audio(.whiteNoise) {
            $0.duration = 1
            $0.rmsDB = -60
            $0.seed = 7
        }
        #expect(try build(noise).samples == (try build(noise).samples))
        #expect(try build(noise).samples.count == 16_000)
        #expect(
            try build(
                audio(.whiteNoise) {
                    $0.duration = 1
                    $0.rmsDB = -60
                }
            ).samples.count == 16_000)
    }

    @Test func missingFieldsAreNamed() {
        for (kind, field) in [
            (CorpusManifest.Audio.Kind.file, "file"), (.gain, "file"), (.mix, "speech"), (.concatenate, "files"),
            (.silence, "duration"), (.whiteNoise, "rmsDB"),
        ] {
            #expect(throws: CorpusAudioError.missingField(recording: "r", field: field)) {
                try build(audio(kind))
            }
        }
    }
}

@Suite struct CorpusEvalTests {
    private let manifest = CorpusManifest(
        version: "9.9.9",
        recordings: [
            .init(id: "exact", audio: audio(.silence) { $0.duration = 1 }, reference: "Hello there.", tags: ["a"]),
            .init(
                id: "wrong", audio: audio(.silence) { $0.duration = 2 }, language: "fr",
                reference: "send the report today", tags: ["a", "b"]),
            .init(id: "none", audio: audio(.silence) { $0.duration = 3 }, reference: "", tags: ["no-speech"]),
        ])

    private func run(silenceText: String = "", passes: Int = 3) async throws -> CorpusRun {
        let engine = CountEngine(transcripts: [
            16_000: "hello there", 32_000: "send a report today", 48_000: silenceText,
        ])
        let items = try CorpusEval.items(manifest: manifest) { _ in PipelinePayload(samples: []) }
        return try await CorpusEval.run(
            pipeline: Pipeline([StageSlot(engine)]), engine: "scripted", corpusVersion: manifest.version,
            items: items, passes: passes)
    }

    @Test func scoresOverallAndPerTag() async throws {
        let run = try await run()
        #expect(run.engine == "scripted")
        #expect(run.stages == ["speech-engine"])
        #expect(run.wordErrors() == WordErrorSummary(recordings: 2, words: 6, errors: 1))
        #expect(run.wordErrors(tag: "b") == WordErrorSummary(recordings: 1, words: 4, errors: 1))
        #expect(run.wordErrors(tag: "a").rate == 1.0 / 6.0)
        #expect(run.wordErrors(tag: "missing").rate == 0)
        #expect(run.speechTags == ["a", "b"])
        #expect(run.noSpeech.map(\.id) == ["none"])
        #expect(run.textOnNoSpeech.isEmpty)
        #expect(run.results[1].language == "fr")
        #expect(run.audioSeconds == 6)
    }

    @Test func countsTextOnRecordingsWithoutSpeech() async throws {
        #expect(try await run(silenceText: "Thank you.").textOnNoSpeech.map(\.hypothesis) == ["Thank you."])
    }

    @Test func separatesFirstAndWarmPasses() async throws {
        let run = try await run()
        #expect(run.results.allSatisfy { $0.warmMilliseconds.count == 2 && $0.firstPassMilliseconds >= 0 })
        #expect(run.warmLatency()?.count == 4)
        #expect(run.warmLatency(audioSeconds: 1.5...2.5)?.count == 2)
        #expect(run.warmLatency(audioSeconds: 8...12) == nil)
        #expect(run.stageMedians.keys.sorted() == ["speech-engine"])
        let single = try await self.run(passes: 0)
        #expect(single.warmLatency() == nil)
        #expect(single.stageMedians.isEmpty)
    }

    @Test func survivesARoundTripThroughDisk() async throws {
        let run = try await run()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try run.write(to: url)
        #expect(try CorpusRun.load(contentsOf: url) == run)
    }
}

@Suite struct LatencyStatsTests {
    @Test func interpolatesPercentiles() throws {
        let stats = try #require(LatencyStats([40, 10, 30, 20]))
        #expect(stats.count == 4)
        #expect(stats.p50 == 25)
        #expect(abs(stats.p95 - 38.5) < 0.0001)
        #expect(stats.maximum == 40)
        #expect(LatencyStats([7])?.p95 == 7)
        #expect(LatencyStats([]) == nil)
        #expect(LatencyStats.percentile(0.5, of: []) == 0)
        #expect(LatencyStats.percentile(2, of: [1, 2]) == 2)
    }
}

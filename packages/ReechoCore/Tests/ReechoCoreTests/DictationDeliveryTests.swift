import Testing

@testable import ReechoCore

private struct FakeTranscriber: DictationTranscribing {
    struct Broken: Error {}
    var text = "hello world"
    var fails = false
    var gate: Gate?

    func transcribe(_ recording: PipelinePayload) async throws -> String {
        await gate?.wait()
        if fails { throw Broken() }
        return text
    }
}

/// Holds its caller until opened, to put a dictation's work in flight.
private actor Gate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        for waiter in waiters { waiter.resume() }
        waiters = []
    }
}

private actor FakeInserter: DictationTextInserting {
    private let status: InsertionOutcome.Status
    private let gate: Gate?
    private(set) var texts: [String] = []

    init(_ status: InsertionOutcome.Status = .inserted(by: .accessibility, verified: true), gate: Gate? = nil) {
        self.status = status
        self.gate = gate
    }

    func insert(_ text: String) async -> InsertionOutcome {
        texts.append(text)
        await gate?.wait()
        return InsertionOutcome(
            status: status,
            target: InsertionTarget(),
            attempts: status == .failed ? [StrategyAttempt(kind: .pasteboard, result: .failed(reason: "no"))] : []
        )
    }
}

private final class FakeRecorder: RecordingSource {
    struct NoMicrophone: Error {}
    var recording: PipelinePayload? = PipelinePayload(samples: [0.1, 0.2])
    var fails = false
    var calls: [String] = []

    func startRecording(onLevel: @escaping @Sendable (AudioLevel) -> Void) throws {
        calls.append("start")
        onLevel(AudioLevel(rms: 0.5, peak: 0.5))
        if fails { throw NoMicrophone() }
    }

    func stopRecording() -> PipelinePayload? {
        calls.append("stop")
        return recording
    }
}

@MainActor
@Suite struct DictationDeliveryTests {
    private let audio = PipelinePayload(samples: [0.1])

    private func processing(
        transcriber: FakeTranscriber = FakeTranscriber(),
        inserter: any DictationTextInserting,
        history: LastTranscriptStore = LastTranscriptStore()
    ) -> DictationController {
        let controller = DictationController(
            capture: RecorderCapture(source: FakeRecorder()), transcriber: transcriber, inserter: inserter,
            history: history)
        controller.handle(.startRequested)
        controller.handle(.stopRequested)
        return controller
    }

    @Test func aRecordingIsTranscribedInsertedAndTheSessionEndsIdle() async {
        let inserter = FakeInserter()
        let history = LastTranscriptStore()
        let controller = processing(inserter: inserter, history: history)
        var outcomes: [InsertionOutcome] = []
        controller.onInsertion = { outcomes.append($0) }

        await controller.process(recording: audio)
        #expect(controller.state == .idle)
        #expect(await inserter.texts == ["hello world"])
        #expect(history.last == "hello world")
        #expect(outcomes.count == 1)
        #expect(
            controller.session.history.map(\.event)
                == [.startRequested, .stopRequested, .transcriptReady, .insertionFinished])
    }

    @Test func aFailedInsertionKeepsTheTranscriptAndFailsTheSessionVisibly() async {
        let history = LastTranscriptStore()
        let controller = processing(inserter: FakeInserter(.failed), history: history)
        await controller.process(recording: audio)
        #expect(controller.state == .failed(reason: "Not inserted (pasteboard: no)"))
        #expect(history.last == "hello world")
    }

    @Test func onlyTranscribedAudioReportsRecordedInsertion() async {
        let inserter = FakeInserter()
        let controller = processing(inserter: inserter)
        var recorded: [InsertionOutcome] = []
        var total = 0
        controller.onRecordedInsertion = { recorded.append($0) }
        controller.onInsertion = { _ in total += 1 }

        _ = await controller.reinsert(transcript: "busy", entry: nil)
        await controller.process(recording: audio)
        #expect(recorded.count == 1)
        #expect(recorded.first?.isInserted == true)

        _ = await controller.reinsert(transcript: "paste last", entry: nil)
        await controller.dictate(transcript: "scripted text")
        #expect(total == 3)
        #expect(recorded.count == 1)
    }

    @Test func aRefusedInsertionKeepsTheTranscriptAndFailsTheSessionVisibly() async {
        let history = LastTranscriptStore()
        let controller = processing(inserter: FakeInserter(.refused(.secureField)), history: history)
        await controller.process(recording: audio)
        #expect(controller.state == .failed(reason: "Not inserted: the focused field is a password field"))
        #expect(history.last == "hello world")
    }

    @Test func theTranscriptIsRecordedBeforeInsertionStarts() async {
        let gate = Gate()
        let history = LastTranscriptStore()
        let controller = processing(inserter: FakeInserter(gate: gate), history: history)
        let work = Task { await controller.process(recording: audio) }
        while controller.state != .inserting { await Task.yield() }
        #expect(history.last == "hello world")
        await gate.open()
        await work.value
        #expect(controller.state == .idle)
    }

    @Test func withoutAnInserterTheTranscriptIsStillKept() async {
        let history = LastTranscriptStore()
        let controller = DictationController(
            capture: RecorderCapture(source: FakeRecorder()), transcriber: FakeTranscriber(), history: history)
        controller.handle(.startRequested)
        controller.handle(.stopRequested)
        await controller.process(recording: audio)
        #expect(controller.state == .failed(reason: "Not inserted ()"))
        #expect(history.last == "hello world")
    }

    @Test func anEmptyTranscriptReturnsToIdleWithoutInserting() async {
        let inserter = FakeInserter()
        let history = LastTranscriptStore()
        let controller = processing(transcriber: FakeTranscriber(text: ""), inserter: inserter, history: history)
        await controller.process(recording: audio)
        #expect(controller.state == .idle)
        #expect(await inserter.texts.isEmpty)
        #expect(history.last == nil)
    }

    @Test func theStandInTranscriberHearsNothing() async throws {
        #expect(try await UnavailableTranscriber().transcribe(audio).isEmpty)
        let controller = DictationController(capture: RecorderCapture(source: FakeRecorder()))
        controller.handle(.startRequested)
        controller.handle(.stopRequested)
        await controller.process(recording: audio)
        #expect(controller.state == .idle)
    }

    @Test func aRecordingRunsThroughTheDictationPipeline() async throws {
        let engine = FakeSpeechEngine(transcript: "hello world")
        let inserter = FakeInserter()
        let controller = processing(inserter: inserter)
        let transcriber = try PipelineTranscriber(engine: engine)
        let speech = PipelinePayload(
            samples: Signal.speech(duration: 1, sampleRate: 16_000), sampleRate: 16_000)
        let text = try await transcriber.transcribe(speech)
        #expect(text == RuleFormatter().format("hello world"))
        // Silence never reaches the engine and produces no text.
        let silence = PipelinePayload(samples: Signal.silence(duration: 1, sampleRate: 16_000))
        #expect(try await transcriber.transcribe(silence).isEmpty)
        #expect(engine.transcribedSampleCounts.count == 1)

        await controller.deliver(transcript: text)
        #expect(await inserter.texts == [text])
    }

    @Test func theDictationLanguageReachesTheFormatter() async throws {
        let speech = PipelinePayload(samples: Signal.speech(duration: 1, sampleRate: 16_000), sampleRate: 16_000)
        let engine = FakeSpeechEngine(transcript: "tenho um gato")
        // English rules drop "um" as a filler; in Portuguese it is the word for "a".
        #expect(try await PipelineTranscriber(engine: engine, language: { "en" }).transcribe(speech) == "Tenho gato.")
        let portuguese = try PipelineTranscriber(engine: engine, language: { "pt-BR" })
        #expect(try await portuguese.transcribe(speech) == "Tenho um gato.")
        // A language carried by the recording wins over the setting.
        var tagged = speech
        tagged.language = "en"
        #expect(try await portuguese.transcribe(tagged) == "Tenho gato.")
    }

    @Test func aTranscriptionErrorFailsTheSession() async {
        let inserter = FakeInserter()
        let controller = processing(transcriber: FakeTranscriber(fails: true), inserter: inserter)
        await controller.process(recording: audio)
        #expect(controller.state == .failed(reason: "Transcription failed: Broken()"))
        #expect(await inserter.texts.isEmpty)
    }

    @Test func aRecordingOutsideProcessingIsIgnored() async {
        let inserter = FakeInserter()
        let controller = DictationController(inserter: inserter)
        await controller.process(recording: audio)
        await controller.deliver(transcript: "hello")
        #expect(controller.state == .idle)
        #expect(await inserter.texts.isEmpty)
    }

    @Test func aCancelledDictationDoesNotInsertItsTranscriptLater() async {
        let gate = Gate()
        let inserter = FakeInserter()
        let controller = processing(transcriber: FakeTranscriber(gate: gate), inserter: inserter)
        let work = Task { await controller.process(recording: audio) }
        await Task.yield()
        // The user cancels and starts again while the first recording is still being transcribed.
        controller.handle(.cancelRequested)
        controller.handle(.startRequested)
        controller.handle(.stopRequested)
        await gate.open()
        await work.value
        #expect(controller.state == .processing)
        #expect(await inserter.texts.isEmpty)
    }

    @Test func aCancelledDictationDoesNotFailTheNextOne() async {
        let gate = Gate()
        let controller = processing(transcriber: FakeTranscriber(fails: true, gate: gate), inserter: FakeInserter())
        let work = Task { await controller.process(recording: audio) }
        await Task.yield()
        controller.handle(.cancelRequested)
        controller.handle(.startRequested)
        await gate.open()
        await work.value
        #expect(controller.state == .recording)
    }

    @Test func anInsertionThatOutlivesItsDictationDoesNotEndTheNextOne() async {
        let gate = Gate()
        let controller = processing(inserter: FakeInserter(.failed, gate: gate))
        let work = Task { await controller.process(recording: audio) }
        while controller.state != .inserting { await Task.yield() }
        controller.handle(.failure(reason: "stopped"))
        controller.handle(.reset)
        controller.handle(.startRequested)
        await gate.open()
        await work.value
        #expect(controller.state == .recording)
    }

    @Test func dictatingExistingTextRunsAWholeSessionWithoutRecording() async {
        let recorder = FakeRecorder()
        let inserter = FakeInserter()
        let other = FakeInserter()
        let history = LastTranscriptStore()
        let controller = DictationController(
            capture: RecorderCapture(source: recorder), inserter: inserter, history: history)

        await controller.dictate(transcript: "sample")
        #expect(controller.state == .idle)
        #expect(await inserter.texts == ["sample"])
        #expect(history.last == "sample")
        #expect(recorder.calls.isEmpty)
        #expect(
            controller.session.history.suffix(4).map(\.to) == [.recording, .processing, .inserting, .idle])

        await controller.dictate(transcript: "forced", using: other)
        #expect(await other.texts == ["forced"])
        #expect(await inserter.texts == ["sample"])
    }

    @Test func dictatingExistingTextRecoversFromAFailedSessionButDoesNotInterruptOne() async {
        let inserter = FakeInserter()
        let controller = DictationController(inserter: inserter)
        controller.handle(.startRequested)
        controller.handle(.failure(reason: "broken"))
        await controller.dictate(transcript: "after failure")
        #expect(await inserter.texts == ["after failure"])

        controller.handle(.startRequested)
        await controller.dictate(transcript: "while recording")
        #expect(controller.state == .recording)
        #expect(await inserter.texts == ["after failure"])
    }
}

@MainActor
@Suite struct RecorderCaptureTests {
    @Test func aHotkeyPressRecordsAndTheRecordingReachesTheController() async {
        let recorder = FakeRecorder()
        let capture = RecorderCapture(source: recorder)
        let inserter = FakeInserter()
        let controller = DictationController(
            capture: capture, transcriber: FakeTranscriber(text: "spoken"), inserter: inserter)
        var work: Task<Void, Never>?
        capture.onRecording = { recording in work = Task { await controller.process(recording: recording) } }

        controller.handle(.startRequested)
        #expect(recorder.calls == ["start"])
        controller.handle(.stopRequested)
        #expect(recorder.calls == ["start", "stop"])
        await work?.value
        #expect(await inserter.texts == ["spoken"])
        #expect(controller.state == .idle)
    }

    @Test func aRecordingWithoutAudioEndsAtIdle() {
        for recording in [nil, PipelinePayload()] {
            let recorder = FakeRecorder()
            recorder.recording = recording
            let capture = RecorderCapture(source: recorder)
            var delivered = 0
            capture.onRecording = { _ in delivered += 1 }
            let controller = DictationController(capture: capture)
            controller.handle(.startRequested)
            controller.handle(.stopRequested)
            #expect(controller.state == .idle)
            #expect(delivered == 0)
        }
    }

    @Test func aRecorderThatCannotStartFailsTheSession() {
        let recorder = FakeRecorder()
        recorder.fails = true
        let controller = DictationController(capture: RecorderCapture(source: recorder))
        controller.handle(.startRequested)
        #expect(controller.state == .failed(reason: "NoMicrophone()"))
        #expect(recorder.calls == ["start", "stop"])
    }

    @Test func cancellingStopsTheRecorderAndDropsTheAudio() {
        let recorder = FakeRecorder()
        let capture = RecorderCapture(source: recorder)
        var delivered = 0
        capture.onRecording = { _ in delivered += 1 }
        let controller = DictationController(capture: capture)
        controller.handle(.startRequested)
        controller.handle(.cancelRequested)
        #expect(recorder.calls == ["start", "stop"])
        #expect(delivered == 0)
    }

    @Test func passesLevelsOnAndCutsTheLeadIn() {
        let recorder = FakeRecorder()
        recorder.recording = PipelinePayload(samples: [0.1, 0.2, 0.3, 0.4], sampleRate: 10)
        let capture = RecorderCapture(source: recorder)
        let levels = Levels()
        var recordings: [PipelinePayload] = []
        capture.onLevel = { levels.add($0) }
        capture.onRecording = { recordings.append($0) }
        capture.leadIn = { 0.2 }
        let controller = DictationController(capture: capture)
        #expect(controller.capturesAudio)
        controller.handle(.startRequested)
        controller.handle(.stopRequested)
        #expect(levels.all == [AudioLevel(rms: 0.5, peak: 0.5)])
        #expect(recordings.map(\.samples) == [[0.3, 0.4]])

        // A recording no longer than the lead-in holds nothing to transcribe.
        capture.leadIn = { 1 }
        controller.handle(.cancelRequested)
        controller.handle(.startRequested)
        controller.handle(.stopRequested)
        #expect(recordings.count == 1)
        #expect(controller.state == .idle)
        #expect(PipelinePayload(samples: [1], sampleRate: 0).droppingFirst(seconds: 1).samples == [1])
    }
}

private final class Levels: @unchecked Sendable {
    private(set) var all: [AudioLevel] = []
    func add(_ level: AudioLevel) { all.append(level) }
}

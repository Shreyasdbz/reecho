// Owns Studio's microphone, library selection and current playback; the app retains it across navigation.

@preconcurrency import AVFoundation
import AppKit
import CoreGraphics
import Darwin
import Observation
import ReechoCore
import ReechoParakeet
@preconcurrency import ScreenCaptureKit
import UniformTypeIdentifiers

@MainActor
@Observable
final class StudioModel: NSObject, AVAudioPlayerDelegate {
    enum Phase: Equatable {
        case idle, preparing, choosingApp, choosingScreen, importing
        case recording(started: Date, accumulated: TimeInterval)
        case paused(accumulated: TimeInterval)
        case saving, transcribing, detecting, cancelling, deleting
    }

    private(set) var phase = Phase.idle {
        didSet {
            guard (oldValue == .idle) != (phase == .idle) else { return }
            if isBusy {
                readAloud.stop()
                viewRevision += 1
                loadingLibrary = false
            } else if needsSummaryRefresh {
                needsSummaryRefresh = false
                Task { [weak self] in
                    guard let self, !isBusy, !loadingLibrary else { return }
                    refresh()
                }
            }
            onBusyChange?()
        }
    }
    private(set) var entries: [MemoEntry] = []
    private(set) var selection: MemoEntry?
    var recordingFilter =
        UserDefaults.standard.string(forKey: "studio.recordings.filter")
        .flatMap(RecordingFilter.init(rawValue:)) ?? .all
    {
        didSet { UserDefaults.standard.set(recordingFilter.rawValue, forKey: "studio.recordings.filter") }
    }
    var recordingQuery = ""
    private(set) var lastPublishedRecordingID: UUID?
    private(set) var speakerTurns: [MeetingTurn]?
    private(set) var passages: [MemoPassage]?
    private(set) var transcript: String?
    private var captionAvailabilityIssue: String?
    let summaries = StudioSummaries()
    let readAloud = StudioReadAloud()
    private(set) var livePassages: [String] = []
    private(set) var liveTitle: String?
    private(set) var liveUnavailable = false
    private(set) var liveMeter: StudioInputMeter?
    private(set) var readingText = false
    private(set) var playing = false
    private(set) var loadingAudio = false
    private(set) var duration: TimeInterval = 0
    private var pausedPosition: TimeInterval = 0
    var playhead: TimeInterval { playing ? (player?.currentTime ?? pausedPosition) : pausedPosition }
    private(set) var loadingLibrary = false
    var notice: String?
    private(set) var captureNotice: String?
    private(set) var videoExportProgress: Double?
    private(set) var cancellingVideoExport = false
    @ObservationIgnored private var videoExportTask: Task<Void, Never>?
    var isBusy: Bool { phase != .idle }
    var isRecording: Bool {
        if case .recording = phase { return true }
        return false
    }
    var isPaused: Bool {
        if case .paused = phase { return true }
        return false
    }
    var isRecordingOrPaused: Bool { isRecording || isPaused }
    private(set) var isScreenRecording = false
    var needsScreenFinalization: Bool { finishScreen != nil || screenFinalization != nil }

    func elapsedSeconds(at date: Date = Date()) -> Int {
        switch phase {
        case .recording(let started, let accumulated):
            return Int(max(0, accumulated + date.timeIntervalSince(started)))
        case .paused(let accumulated):
            return Int(max(0, accumulated))
        default:
            return 0
        }
    }

    func meetingOverlayState(at date: Date = Date()) -> MeetingOverlayState {
        switch phase {
        case .recording:
            return .recording(
                elapsedSeconds: elapsedSeconds(at: date),
                livePreview: MeetingOverlayState.previewLine(from: livePassages))
        case .paused:
            return .paused(elapsedSeconds: elapsedSeconds(at: date))
        case .saving:
            return .saving(status: "Saving…")
        case .transcribing:
            return .saving(status: "Transcribing…")
        case .detecting:
            return .saving(status: "Finding speakers…")
        default:
            return .inactive
        }
    }

    @ObservationIgnored var onBusyChange: (() -> Void)?
    @ObservationIgnored private let library: @MainActor () throws -> LibraryFolder
    @ObservationIgnored private let pipeline: MemoTranscription
    @ObservationIgnored private let liveTranscriber: any DictationTranscribing
    @ObservationIgnored private let canPreview: @MainActor () -> Bool
    @ObservationIgnored private let makesAutomaticSummaries: @MainActor () -> Bool
    @ObservationIgnored private var liveInput: StudioLiveTranscription?
    @ObservationIgnored private var liveTask: Task<Void, Never>?
    @ObservationIgnored private var liveID: UUID?
    @ObservationIgnored private var capture: MemoCapture?
    @ObservationIgnored private var finishCall: (() -> String?)?
    @ObservationIgnored private var pauseCall: ((Bool) -> Void)?
    @ObservationIgnored private var finishScreen: (() async -> (hasMovie: Bool, warning: String?))?
    @ObservationIgnored private var screenFinalization: Task<Void, Never>?
    @ObservationIgnored private var active: (memo: VoiceMemo, store: MemoStore)?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var transcriptionTask: Task<Void, Never>?
    @ObservationIgnored private var viewRevision = 0
    @ObservationIgnored private var playbackRevision = 0
    @ObservationIgnored private var textRevision = 0
    @ObservationIgnored private var needsSummaryRefresh = false
    private var currentLibrary: LibraryFolder?
    var libraryFolder: LibraryFolder? { currentLibrary }
    var libraryAvailable: Bool { currentLibrary != nil }

    init(
        transcriber: any DictationTranscribing, canPreview: @escaping @MainActor () -> Bool,
        makesAutomaticSummaries: @escaping @MainActor () -> Bool,
        library: @escaping @MainActor () throws -> LibraryFolder
    ) {
        self.library = library
        self.canPreview = canPreview
        self.makesAutomaticSummaries = makesAutomaticSummaries
        liveTranscriber = transcriber
        pipeline = MemoTranscription(transcriber: transcriber)
        super.init()
        summaries.onSavedSummaryChange = { [weak self] source in
            guard let self, (try? store()) == source else { return }
            if isBusy {
                needsSummaryRefresh = true
            } else {
                refresh()
            }
        }
    }

    func store() throws -> MemoStore {
        let folder = try library()
        return MemoStore(
            library: folder.root, identity: folder.id,
            drafts: URL.applicationSupportDirectory.appendingPathComponent("Reecho/Studio Drafts", isDirectory: true),
            ownerOnly: folder.kind == .local)
    }

    func refresh() { reload(prefer: selection?.id) }

    func dismissCaptureNotice() { captureNotice = nil }

    private func reload(
        prefer id: UUID?, retaining message: String? = nil, revealPublishedRecording: Bool = false,
        keepSelection: Bool = false
    ) {
        guard !isBusy else { return }
        viewRevision += 1
        let revision = viewRevision
        do {
            let folder = try library()
            if folder != currentLibrary { clearLibrary() }
            currentLibrary = folder
            let store = try store()
            loadingLibrary = true
            Task {
                do {
                    let catalog = try await Task.detached { try store.catalog() }.value
                    guard revision == viewRevision else { return }
                    entries = catalog.entries
                    loadingLibrary = false
                    notice = message ?? catalog.warnings.first
                    let preferredID = keepSelection ? selection?.id : id
                    let next = entries.first { $0.id == preferredID } ?? (keepSelection ? nil : entries.first)
                    select(next, preservePlayback: selection?.id == next?.id)
                    if revealPublishedRecording, let next, next.id == id, !next.isDraft {
                        lastPublishedRecordingID = next.id
                    }
                } catch {
                    guard revision == viewRevision else { return }
                    clearLibrary()
                    notice = [message, error.localizedDescription].compactMap { $0 }.joined(separator: " ")
                }
            }
        } catch {
            clearLibrary()
            notice = [message, error.localizedDescription].compactMap { $0 }.joined(separator: " ")
        }
    }

    private func clearLibrary() {
        readAloud.stop()
        stopPlayback()
        entries = []
        selection = nil
        speakerTurns = nil
        passages = nil
        transcript = nil
        captionAvailabilityIssue = nil
        summaries.select(nil)
        textRevision += 1
        readingText = false
        loadingLibrary = false
        currentLibrary = nil
    }

    func select(_ entry: MemoEntry?, preservePlayback: Bool = false) {
        if selection?.id != entry?.id { readAloud.stop() }
        if !preservePlayback { stopPlayback() }
        textRevision += 1
        let revision = textRevision
        selection = entry
        if !preservePlayback || duration == 0 {
            let seconds = entry?.memo.duration ?? 0
            duration = seconds.isFinite && (0...Double(UInt32.max)).contains(seconds) ? seconds : 0
        }
        speakerTurns = nil
        passages = nil
        transcript = nil
        captionAvailabilityIssue = nil
        readingText = false
        guard let entry, !entry.isDraft else {
            summaries.select(nil)
            return
        }
        do {
            let store = try store()
            summaries.select(.init(id: entry.id, store: store))
            readingText = true
            Task {
                do {
                    let text = await Task.detached { Result { try store.transcript(entry.id) } }.value
                    guard textRevision == revision else { return }
                    transcript = try? text.get()
                    if case .failure(let error) = text { notice = error.localizedDescription }
                    let (cues, exportHelp) = try await Task.detached {
                        let cues = try store.passages(entry.id)
                        let help: String?
                        do {
                            help = try CaptionExport.unavailable(transcript: text.get(), passages: cues ?? [])?.rawValue
                        } catch {
                            help = error.localizedDescription
                        }
                        return (cues, help)
                    }.value
                    guard textRevision == revision else { return }
                    passages = cues
                    captionAvailabilityIssue = exportHelp
                    if let cues, !cues.isEmpty {
                        let turns = try await Task.detached { try store.speakerTurns(entry.id) }.value
                        guard textRevision == revision else { return }
                        speakerTurns = turns
                    }
                } catch {
                    guard textRevision == revision else { return }
                    if passages == nil {
                        captionAvailabilityIssue =
                            error is DecodingError
                            ? CaptionExport.Unavailable.invalidTimings.rawValue : error.localizedDescription
                    }
                    notice = error.localizedDescription
                }
                readingText = false
            }
        } catch {
            summaries.select(nil)
            captionAvailabilityIssue = error.localizedDescription
            notice = error.localizedDescription
        }
    }

    func generateSummary() {
        guard let selection, !selection.isDraft, let store = try? store() else { return }
        summaries.enqueue(.init(id: selection.id, store: store), automatic: false)
    }

    #if DEBUG
        func generateFixtureSummary() {
            guard let selection, !selection.isDraft, let store = try? store() else { return }
            summaries.generateFixture(for: .init(id: selection.id, store: store))
        }
    #endif

    func start(meetingTitle: String? = nil, speakers: Bool = false, callAudio: Bool = false) {
        guard !isBusy else { return }
        stopPlayback()
        notice = nil
        captureNotice = nil
        phase = .preparing
        Task { [self] in
            do {
                let store = try store()
                guard await MemoCapture.requestAccess() else { throw MicrophoneError.permissionDenied }
                guard phase == .preparing else { return }
                let memo: VoiceMemo
                let preview = canPreview() ? StudioLiveTranscription() : nil
                let meter = StudioInputMeter()
                if callAudio, #available(macOS 15, *) {
                    let picker = CallAppPicker()
                    do {
                        phase = .choosingApp
                        let filter = try await picker.choose()
                        phase = .preparing
                        memo = VoiceMemo(meetingTitle: meetingTitle, speakers: speakers)
                        let url = try await Task.detached { try store.begin(memo) }.value
                        do {
                            let call = try CallAudioCapture(at: url, live: preview, meter: meter) {
                                [weak self] warning in
                                guard self?.active?.memo.id == memo.id else { return }
                                self?.stop(warning: warning)
                            }
                            try await call.start(filter: filter)
                            finishCall = {
                                picker.close()
                                return call.stop()
                            }
                            pauseCall = { call.setPaused($0) }
                        } catch {
                            try? store.discardUnstarted(memo)
                            throw error
                        }
                    } catch {
                        picker.close()
                        throw error
                    }
                } else {
                    memo = VoiceMemo(meetingTitle: meetingTitle, speakers: speakers)
                    let url = try await Task.detached { try store.begin(memo) }.value
                    let capture = MemoCapture(at: url, live: preview, meter: meter) { [weak self] warning in
                        guard self?.active?.memo.id == memo.id else { return }
                        self?.stop(warning: warning)
                    }
                    do {
                        try capture.start()
                    } catch {
                        try? await Task.detached { try store.discardUnstarted(memo) }.value
                        throw error
                    }
                    self.capture = capture
                }
                active = (memo, store)
                liveMeter = meter
                phase = .recording(started: Date(), accumulated: 0)
                startLivePreview(preview, memo: memo)
            } catch {
                captureNotice =
                    error is CancellationError
                    ? nil : (error as? MicrophoneError)?.message ?? error.localizedDescription
                phase = .idle
                reload(prefer: selection?.id)
            }
        }
    }

    func startScreenRecording() {
        guard !isBusy else { return }
        guard #available(macOS 15, *) else {
            captureNotice = "Screen recording requires macOS 15 or later."
            return
        }
        stopPlayback()
        notice = nil
        captureNotice = nil
        phase = .preparing
        isScreenRecording = true
        Task {
            let picker = CallAppPicker()
            do {
                let store = try store()
                guard try library().kind == .local else { throw MemoError.screenRecordingRequiresLocalLibrary }
                phase = .choosingScreen
                let filter = try await picker.choose(modes: [.singleDisplay, .singleWindow])
                phase = .preparing
                guard await MemoCapture.requestAccess() else { throw MicrophoneError.permissionDenied }
                let memo = VoiceMemo(screenRecording: true)
                let movie = try await Task.detached { try store.begin(memo) }.value
                let capture: ScreenRecordingCapture
                do {
                    capture = try ScreenRecordingCapture(
                        filter: filter, movie: movie, protect: { try store.protectScreenRecordingDraft(memo) }
                    ) { [weak self] warning in
                        guard self?.active?.memo.id == memo.id else { return }
                        self?.finalizeScreen(warning: warning)
                    }
                } catch {
                    try? await Task.detached { try store.discardUnstarted(memo) }.value
                    throw error
                }
                active = (memo, store)
                finishScreen = {
                    let result = await capture.stop()
                    picker.close()
                    return result
                }
                do {
                    try await capture.start(filter: filter)
                } catch {
                    finalizeScreen(warning: screenCaptureMessage(error, duringSharing: true))
                    return
                }
                guard active?.memo.id == memo.id, finishScreen != nil else { return }
                phase = .recording(started: Date(), accumulated: 0)
            } catch {
                picker.close()
                isScreenRecording = false
                captureNotice =
                    error is CancellationError
                    ? nil : screenCaptureMessage(error, duringSharing: phase == .choosingScreen)
                phase = .idle
            }
        }
    }

    @available(macOS 15, *)
    private func screenCaptureMessage(_ error: Error, duringSharing: Bool) -> String {
        if let microphone = error as? MicrophoneError { return microphone.message }
        let cause = error as NSError
        if duringSharing, !(error is ScreenRecordingCapture.CaptureError),
            cause.domain == SCStreamErrorDomain && cause.code == SCStreamError.userDeclined.rawValue
                || !CGPreflightScreenCaptureAccess()
        {
            return
                "Screen Recording access is off. Allow Reecho in System Settings → Privacy & Security → Screen & System Audio Recording, then try again."
        }
        return error.localizedDescription
    }

    private func finalizeScreen(warning: String? = nil, publish: Bool = true, summarizeAfterSave: Bool = false) {
        guard let finishScreen, let active else { return }
        self.finishScreen = nil
        self.active = nil
        phase = .saving
        screenFinalization = Task {
            let result = await finishScreen()
            if !result.hasMovie {
                try? await Task.detached { try active.store.discardUnstarted(active.memo) }.value
            }
            isScreenRecording = false
            screenFinalization = nil
            guard publish else { return }
            let message = warning ?? result.warning
            if result.hasMovie {
                transcribe(
                    memo: active.memo, needsPublishing: true, store: active.store, warning: message,
                    summarizeAfterSave: summarizeAfterSave)
            } else {
                captureNotice = message ?? "No screen video was captured."
                phase = .idle
            }
        }
    }

    func finishScreenForTermination() async {
        finalizeScreen(publish: false)
        await screenFinalization?.value
    }

    private func startLivePreview(_ input: StudioLiveTranscription?, memo: VoiceMemo) {
        livePassages = []
        liveTitle = memo.customTitle ?? (memo.meetingOrigin == nil ? "Voice Memo" : "Meeting")
        liveUnavailable = input == nil
        liveID = memo.id
        liveInput = input
        guard let input else { return }
        liveTask = Task.detached { [weak self, liveTranscriber] in
            do {
                try await input.run(transcriber: liveTranscriber) { [weak self] update in
                    await self?.appendLive(update.text, for: memo.id)
                }
            } catch is CancellationError {
            } catch {
                input.finish()
                await self?.failLivePreview(for: memo.id)
            }
        }
    }

    private func appendLive(_ text: String, for id: UUID) {
        guard liveID == id, isRecordingOrPaused else { return }
        livePassages.append(text)
    }

    private func failLivePreview(for id: UUID) {
        guard liveID == id, isRecordingOrPaused else { return }
        liveUnavailable = true
    }

    private func endLivePreview() -> Task<Void, Never>? {
        liveID = nil
        liveMeter = nil
        liveInput?.finish()
        liveInput = nil
        liveTask?.cancel()
        defer { liveTask = nil }
        return liveTask
    }

    func importMeeting(from source: URL, title: String, speakers: Bool, shareWithAssistantsByDefault: Bool) {
        guard !isBusy else { return }
        stopPlayback()
        notice = nil
        captureNotice = nil
        phase = .importing
        Task {
            do {
                let store = try store()
                let memo = VoiceMemo(
                    meetingTitle: title, speakers: speakers,
                    sharingOverride: shareWithAssistantsByDefault ? nil : false)
                try await Task.detached {
                    let destination = try store.begin(memo)
                    do { try MeetingAudioImport.copy(from: source, to: destination) } catch {
                        try? store.discardUnstarted(memo)
                        throw error
                    }
                }.value
                transcribe(memo: memo, needsPublishing: true, store: store, warning: nil)
            } catch {
                captureNotice = "Could not import this recording. " + error.localizedDescription
                phase = .idle
            }
        }
    }

    func pause() {
        guard !isScreenRecording, case .recording(let started, let accumulated) = phase else { return }
        let total = max(0, accumulated + Date().timeIntervalSince(started))
        capture?.setPaused(true)
        pauseCall?(true)
        phase = .paused(accumulated: total)
    }

    func resume() {
        guard case .paused(let accumulated) = phase else { return }
        capture?.setPaused(false)
        pauseCall?(false)
        phase = .recording(started: Date(), accumulated: accumulated)
    }

    func stop() { stop(warning: nil, summarizeAfterSave: true) }

    private func stop(warning: String?, summarizeAfterSave: Bool = false) {
        guard isRecordingOrPaused, let active else { return }
        if isScreenRecording {
            finalizeScreen(warning: warning, summarizeAfterSave: summarizeAfterSave)
            return
        }
        let preview = endLivePreview()
        let microphoneDraft = capture?.stop()
        capture = nil
        pauseCall = nil
        let callWarning = finishCall?()
        finishCall = nil
        self.active = nil
        transcribe(
            memo: active.memo, needsPublishing: true, store: active.store, warning: warning ?? callWarning,
            microphoneDraft: microphoneDraft, afterPreview: preview, summarizeAfterSave: summarizeAfterSave)
    }

    /// Flush the recorder synchronously. On relaunch the draft can be played or finished in Studio.
    func finishForTermination() {
        _ = endLivePreview()
        pauseCall = nil
        _ = finishCall?()
        finishCall = nil
        capture?.stop()
        capture = nil
        stopPlayback()
    }

    func retry(generatingTimings: Bool = false) {
        guard !isBusy, let entry = selection else { return }
        do {
            transcribe(
                memo: entry.memo, needsPublishing: entry.isDraft, store: try store(), warning: nil,
                generatingTimings: generatingTimings)
        } catch { notice = error.localizedDescription }
    }

    private func transcribe(
        memo: VoiceMemo, needsPublishing: Bool, store: MemoStore, warning: String?, microphoneDraft: URL? = nil,
        afterPreview: Task<Void, Never>? = nil, summarizeAfterSave: Bool = false, generatingTimings: Bool = false
    ) {
        stopPlayback()
        notice = nil
        captureNotice = nil
        phase = needsPublishing ? .saving : .transcribing
        transcriptionTask = Task {
            var result: String?
            var levelWarning: String?
            var published = false
            var savedTranscript = false
            do {
                if needsPublishing {
                    levelWarning = try await Task.detached {
                        var warning: String?
                        if let microphoneDraft {
                            do { try StudioMicrophonePreparation.prepareDraft(at: microphoneDraft) } catch {
                                warning = "Could not adjust microphone levels. The original audio was kept."
                            }
                        }
                        try store.publish(memo)
                        return warning
                    }.value
                    published = true
                }
                phase = .transcribing
                // The selected engine can have a noninterruptible decode in flight.
                await afterPreview?.value
                try Task.checkCancellation()
                let existing = try await Task.detached { try store.passages(memo.id) }.value
                if existing == nil || (generatingTimings && existing?.isEmpty == true) {
                    let entry = MemoEntry(memo: memo, isDraft: false)
                    if memo.isScreenRecording {
                        try await Task.detached { try store.prepareScreenAudio(entry) }.value
                    }
                    let cues = try await pipeline.passages(entry: entry, store: store)
                    try await Task.detached {
                        try store.saveTranscript(cues.map(\.text).joined(separator: " "), for: memo.id)
                        try store.savePassages(cues, for: memo.id, replacingEmpty: generatingTimings)
                    }.value
                    savedTranscript = cues.contains { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                }
                if memo.speakerAnalysisRequested == true,
                    try await Task.detached(operation: { try store.speakerTurns(memo.id) }).value == nil
                {
                    try Task.checkCancellation()
                    phase = .detecting
                    _ = try await MeetingSpeakerModel.analyze(
                        entry: MemoEntry(memo: memo, isDraft: false), store: store)
                }
            } catch is CancellationError where phase == .detecting || phase == .cancelling {
                result = "Recording saved. You can resume from its transcript or speaker options."
            } catch is CancellationError {
                result = "Recording saved. You can transcribe it later."
            } catch {
                result = "Your recording was kept. " + error.localizedDescription
            }
            transcriptionTask = nil
            liveTitle = nil
            livePassages = []
            let messages = [warning, levelWarning, result].compactMap { $0 }
            captureNotice = messages.isEmpty ? nil : messages.joined(separator: " ")
            phase = .idle
            reload(prefer: memo.id, revealPublishedRecording: published)
            if summarizeAfterSave, savedTranscript, makesAutomaticSummaries() {
                summaries.enqueue(.init(id: memo.id, store: store), automatic: true)
            }
        }
    }

    func cancelTranscription() {
        guard phase == .transcribing || phase == .detecting else { return }
        phase = .cancelling
        transcriptionTask?.cancel()
    }

    func canReadAloud(_ content: StudioReadAloud.Content) -> Bool {
        guard !isBusy, !readAloud.voiceOverEnabled, let selection, !selection.isDraft else { return false }
        switch content {
        case .transcript: return transcript?.contains { !$0.isWhitespace } == true
        case .summary: return summaries.summary != nil
        }
    }

    func startReading(_ content: StudioReadAloud.Content, settings: ReechoSettings) {
        guard canReadAloud(content) else { return }
        stopPlayback()
        let started: Bool
        switch content {
        case .transcript:
            guard let transcript else { return }
            let passages = passages ?? []
            let speakers =
                settings.studioSpeechSpeakers
                ? MeetingTurn.passageSpeakers(for: passages, turns: speakerTurns ?? []).map { $0?.name }
                : []
            started = readAloud.start(
                content, text: transcript, passages: passages.map(\.text), speakers: speakers, settings: settings)
        case .summary:
            guard let text = summaries.summary?.paragraph else { return }
            started = readAloud.start(content, text: text, settings: settings)
        }
        if !started, !NSWorkspace.shared.isVoiceOverEnabled {
            notice = "No installed system voice is available for Read Aloud."
        }
    }

    func togglePlayback() {
        readAloud.stop()
        if loadingAudio { return }
        if playing, let player {
            player.pause()
            pausedPosition = player.currentTime
            playing = false
            return
        }
        guard !isBusy, let selection, !selection.memo.isScreenRecording else { return }
        if let player {
            if player.currentTime >= player.duration { player.currentTime = 0 }
            playing = player.play()
            if !playing { notice = MemoError.invalidAudio.localizedDescription }
            return
        }
        playbackRevision += 1
        let revision = playbackRevision
        loadingAudio = true
        Task {
            do {
                let store = try store()
                let player = try await Task.detached {
                    try store.readAudio(selection) { try AVAudioPlayer(contentsOf: $0) }
                }.value
                guard playbackRevision == revision else { return }
                self.player = player
                player.delegate = self
                duration = player.duration
                player.currentTime = pausedPosition < duration ? pausedPosition : 0
                guard player.play() else { throw MemoError.invalidAudio }
                playing = true
            } catch {
                guard playbackRevision == revision else { return }
                stopPlayback()
                notice = error.localizedDescription
            }
            loadingAudio = false
        }
    }

    func seek(to seconds: TimeInterval) {
        guard !isBusy, seconds.isFinite, duration > 0 else { return }
        pausedPosition = min(max(0, seconds), duration)
        player?.currentTime = pausedPosition
    }

    func stopPlayback() {
        playbackRevision += 1
        player?.delegate = nil
        player?.stop()
        player = nil
        playing = false
        pausedPosition = 0
        loadingAudio = false
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let id = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, self.player.map(ObjectIdentifier.init) == id else { return }
            stopPlayback()
            if !flag { notice = MemoError.invalidAudio.localizedDescription }
        }
    }

    func rename(_ memo: VoiceMemo, to title: String) {
        editRecording(memo.id) { try $0.rename(memo, to: title) }
    }

    var selectedPinTarget: MemoEntry? {
        guard libraryAvailable, !isBusy, let selection, !selection.isDraft,
            recordingFilter.includes(selection, matching: recordingQuery)
        else { return nil }
        return selection
    }

    func togglePin(_ entry: MemoEntry) {
        guard libraryAvailable, !isBusy, !entry.isDraft else { return }
        editRecording(entry.id, keepSelection: true) { try $0.setPinned(!entry.memo.isPinned, for: entry.id) }
    }

    enum SpeakerEdit {
        case rename(Int, String)
        case merge(Int, Int)
        case change(Int, MemoPassage, Int?)

        var actionName: String {
            switch self {
            case .rename: "Rename Speaker"
            case .merge: "Merge Speakers"
            case .change: "Change Speaker"
            }
        }
    }

    @discardableResult
    func editSpeaker(
        _ edit: SpeakerEdit, recording id: UUID, replacing snapshot: [MeetingTurn], undo: UndoManager?
    ) -> Bool {
        guard !isBusy, !readingText, selection?.id == id else { return false }
        do {
            let store = try store()
            let updated: [MeetingTurn]
            switch edit {
            case .rename(let number, let name):
                updated = try store.renameSpeaker(number, to: name, in: id, replacing: snapshot, exactSnapshot: true)
            case .merge(let source, let destination):
                updated = try store.mergeSpeaker(source, into: destination, in: id, replacing: snapshot)
            case .change(let index, let passage, let destination):
                updated = try store.changeSpeaker(
                    at: index, passage: passage, to: destination, in: id, replacing: snapshot)
            }
            speakerTurns = updated
            if updated != snapshot, let undo {
                registerSpeakerUndo(undo, store: store, id: id, before: snapshot, after: updated, name: edit.actionName)
            }
            return true
        } catch {
            notice = error.localizedDescription
            if let store = try? store(), let refreshed = try? store.speakerTurns(id) { speakerTurns = refreshed }
            return false
        }
    }

    private func registerSpeakerUndo(
        _ undo: UndoManager, store: MemoStore, id: UUID, before: [MeetingTurn], after: [MeetingTurn], name: String
    ) {
        undo.registerUndo(withTarget: self) { [weak undo] studio in
            MainActor.assumeIsolated {
                do {
                    try store.restoreSpeakerTurns(before, for: id, replacing: after)
                    if studio.selection?.id == id {
                        studio.speakerTurns = before
                    }
                    if let undo {
                        studio.registerSpeakerUndo(undo, store: store, id: id, before: after, after: before, name: name)
                    }
                } catch { studio.notice = error.localizedDescription }
            }
        }
        undo.setActionName(name)
    }

    private func attributedTranscript(_ entry: MemoEntry, store: MemoStore) async throws -> String? {
        try await Task.detached {
            guard let original = try store.transcript(entry.id) else { return nil }
            return try store.attributedTranscript(
                entry.id, original: original, turns: store.speakerTurns(entry.id) ?? [])
        }.value
    }

    @discardableResult
    func copyTranscript(_ entry: MemoEntry) async -> Bool {
        guard !entry.isDraft else { return false }
        do {
            let store = try store()
            let text = try await attributedTranscript(entry, store: store)
            guard let text, !text.isEmpty else {
                notice = "There is no transcript to copy yet."
                return false
            }
            return Clipboard.copy(text)
        } catch {
            notice = error.localizedDescription
            return false
        }
    }

    func captionExportHelp(for entry: MemoEntry) -> String? {
        if entry.isDraft { return CaptionedVideo.Unavailable.draft.rawValue }
        guard selection?.id == entry.id else { return entry.captionExportUnavailable?.rawValue }
        if readingText { return "Wait for the transcript to load." }
        return captionAvailabilityIssue
    }

    func videoExportHelp(for entry: MemoEntry) -> String? {
        switch entry.captionedVideoUnavailable {
        case .audioOnly, .draft, .missingVideo:
            return entry.captionedVideoUnavailable?.rawValue
        case .noTimings, .invalidTimings, nil:
            return captionExportHelp(for: entry)
        }
    }

    private nonisolated static func captionInputs(
        _ entry: MemoEntry, store: MemoStore
    ) throws -> (passages: [MemoPassage], speakers: [MeetingTurn]) {
        let passages = try store.passages(entry.id) ?? []
        if let unavailable = try CaptionExport.unavailable(transcript: store.transcript(entry.id), passages: passages) {
            throw unavailable
        }
        return (passages, try store.speakerTurns(entry.id) ?? [])
    }

    func exportCaptions(_ entry: MemoEntry, as format: CaptionExport.Format) {
        guard libraryAvailable, !isBusy, !entry.isDraft,
            let window = NSApp.keyWindow, window.attachedSheet == nil
        else { return }
        if let help = captionExportHelp(for: entry) {
            notice = help
            return
        }
        do {
            let store = try store()
            Task {
                do {
                    let captions = try await Task.detached {
                        let inputs = try Self.captionInputs(entry, store: store)
                        return try CaptionExport.render(inputs.passages, as: format, speakerTurns: inputs.speakers)
                    }.value
                    guard window.isKeyWindow, window.attachedSheet == nil else { return }
                    let panel = NSSavePanel()
                    let title = entry.memo.displayTitle.replacingOccurrences(of: "/", with: "-")
                    panel.nameFieldStringValue = "\(title).\(format.rawValue)"
                    if let type = UTType(filenameExtension: format.rawValue, conformingTo: .data) {
                        panel.allowedContentTypes = [type]
                    }
                    panel.canCreateDirectories = true
                    panel.isExtensionHidden = false
                    panel.message = "Save a copy of the captions. The recording and transcript won’t change."
                    guard await panel.beginSheetModal(for: window) == .OK, let destination = panel.url else { return }
                    guard destination.pathExtension.lowercased() == format.rawValue else {
                        notice = "Save these captions with the .\(format.rawValue) filename extension."
                        return
                    }
                    try Data(captions.utf8).write(to: destination, options: .atomic)
                } catch {
                    notice = error.localizedDescription
                }
            }
        } catch {
            notice = error.localizedDescription
        }
    }

    func exportCaptionedVideo(_ entry: MemoEntry) {
        guard videoExportTask == nil, !isBusy, libraryAvailable,
            let window = NSApp.keyWindow, window.attachedSheet == nil
        else { return }
        if let help = videoExportHelp(for: entry) {
            notice = help
            return
        }
        videoExportTask = Task {
            defer {
                videoExportProgress = nil
                cancellingVideoExport = false
                videoExportTask = nil
            }
            do {
                let store = try store()
                let (movie, passages, speakers) = try await Task.detached {
                    let movie = try store.readVideo(entry) { $0 }
                    let inputs = try Self.captionInputs(entry, store: store)
                    return (movie, inputs.passages, inputs.speakers)
                }.value
                guard window.isKeyWindow, window.attachedSheet == nil else { return }
                let panel = NSSavePanel()
                let title = entry.memo.displayTitle.replacingOccurrences(of: "/", with: "-")
                panel.title = "Export Video with Captions"
                panel.nameFieldStringValue = "\(title) – Captioned.mp4"
                panel.allowedContentTypes = [.mpeg4Movie, .quickTimeMovie]
                panel.canCreateDirectories = true
                panel.isExtensionHidden = false
                panel.message = "Save a copy with captions. The original recording won’t change."
                guard await panel.beginSheetModal(for: window) == .OK, let destination = panel.url else { return }
                let ext = destination.pathExtension.lowercased()
                guard ["mp4", "mov"].contains(ext) else {
                    notice = "Save the video with an .mp4 or .mov filename extension."
                    return
                }
                try store.validateVideoExportDestination(destination)
                let folder = try FileManager.default.url(
                    for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: destination,
                    create: true)
                defer { try? FileManager.default.removeItem(at: folder) }
                let staged = folder.appendingPathComponent("captioned.\(ext)")
                notice = nil
                videoExportProgress = 0
                try await CaptionedVideo.render(source: movie, to: staged, passages: passages, speakerTurns: speakers) {
                    self.videoExportProgress = $0
                }
                try Task.checkCancellation()
                try store.validateVideoExportDestination(destination)
                guard Darwin.rename(staged.path, destination.path) == 0 else {
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                }
            } catch is CancellationError {
            } catch {
                if !Task.isCancelled { notice = error.localizedDescription }
            }
        }
    }

    func cancelCaptionedVideoExport() {
        cancellingVideoExport = true
        videoExportTask?.cancel()
    }

    func shareTranscript(_ entry: MemoEntry) {
        guard !entry.isDraft, !isBusy, let anchor = NSApp.keyWindow?.contentView else { return }
        do {
            let store = try store()
            Task {
                do {
                    let text = try await Task.detached { try store.transcript(entry.id) }.value
                    guard anchor.window?.isKeyWindow == true else { return }
                    guard let text, !text.isEmpty else {
                        notice = "There is no transcript to share yet."
                        return
                    }
                    NSSharingServicePicker(items: [text]).show(
                        relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
                } catch { notice = error.localizedDescription }
            }
        } catch { notice = error.localizedDescription }
    }

    func editRecording(_ id: UUID, keepSelection: Bool = false, change: @escaping @Sendable (MemoStore) throws -> Void)
    {
        do {
            let store = try store()
            Task {
                do {
                    try await Task.detached { try change(store) }.value
                    reload(prefer: id, keepSelection: keepSelection)
                } catch { notice = error.localizedDescription }
            }
        } catch { notice = error.localizedDescription }
    }

    func delete(_ entry: MemoEntry) {
        guard !isBusy else { return }
        stopPlayback()
        phase = .deleting
        Task {
            var message: String?
            do {
                let store = try store()
                try await Task.detached { try store.delete(entry) }.value
            } catch { message = error.localizedDescription }
            phase = .idle
            reload(prefer: selection?.id, retaining: message)
        }
    }
}

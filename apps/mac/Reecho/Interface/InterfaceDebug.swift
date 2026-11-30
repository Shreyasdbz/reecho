// InterfaceDebug.swift
// Debug builds only: drives the pill, setup and the windows without a
// microphone, for screenshots and for checking each state by hand. Triggered
// by a local distributed notification; nothing leaves the machine. Also a
// recording source that plays an audio file as if it were the microphone, so
// the whole path (hotkey, level, engine, insertion) runs on a Mac without one.
// How to use it: apps/mac/README.md.

#if DEBUG
    import AVFoundation
    import Foundation
    import ReechoCore

    @MainActor
    final class InterfaceDebug {
        /// `userInfo` (all values strings, all optional):
        /// - "pill": a `PillPhase.name` to hold the pill in, or "live" to let it follow the session again;
        ///   "level" (0...1) sets the waveform level, "message" the error or attention text.
        /// - "reduceMotion": "1" or "0" overrides the system setting for the pill; "system" follows it.
        /// - "health": "live", or a comma-separated list of "microphoneDenied", "microphoneMissing",
        ///   "accessibilityMissing", "modelFailed", "modelDownloading".
        /// - "onboarding": an `OnboardingStep` to open setup at; "reset" forgets that setup was done.
        /// - "window": "main" (with "page": a `MainPage` name), "onboarding", or "close" to close both.
        /// - "appearance": "light", "dark" or "system".
        /// - "history": a transcript to add to the history, as a finished dictation would.
        /// - "session": "start", "stop" or "cancel", as the hotkey would send; "lock" as its double
        ///   press would.
        /// - "mode": "pushToTalk" or "toggle".
        /// - "pillVisibility": "always" or "whileDictating".
        /// - "doublePress": "1" or "0" switches the double-press lock on or off.
        /// - "summary": "fixture" generates a summary for the selected recording without Apple Intelligence.
        static let notification = Notification.Name("app.reecho.mac.debug.interface")

        private var observer: (any NSObjectProtocol)?

        init(model: AppModel) {
            observer = DistributedNotificationCenter.default().addObserver(
                forName: Self.notification, object: nil, queue: .main
            ) { [weak model] notification in
                let info = (notification.userInfo ?? [:]).reduce(into: [String: String]()) { result, pair in
                    if let key = pair.key as? String, let value = pair.value as? String { result[key] = value }
                }
                Task { @MainActor in
                    if let model { Self.apply(info, to: model) }
                }
            }
        }

        private static func apply(_ info: [String: String], to model: AppModel) {
            if let mode = info["mode"] { model.settings.hotkeyMode = HotkeyMode(storedValue: mode) }
            if let visibility = info["pillVisibility"] {
                model.settings.pillVisibility = PillVisibility(storedValue: visibility)
            }
            if let doublePress = info["doublePress"] { model.settings.doublePressLocks = doublePress == "1" }
            if let indicator = info["studioIndicator"] {
                model.settings.values.studioRecordingIndicatorEnabled = indicator == "1"
            }
            if let meetingOverlay = info["meetingOverlay"] {
                model.settings.values.meetingOverlayEnabled = meetingOverlay == "1"
            }
            if let minimized = info["meetingMinimized"] {
                model.pill.isMeetingOverlayMinimized = minimized == "1"
            }
            if let live = info["liveIndicator"] {
                switch live {
                case "recording":
                    model.pill.forcedLiveIndicator = .recording
                    model.pill.forcedLiveIndicatorHover = false
                case "hover":
                    model.pill.forcedLiveIndicator = .recording
                    model.pill.forcedLiveIndicatorHover = true
                case "paused":
                    model.pill.forcedLiveIndicator = .paused
                    model.pill.forcedLiveIndicatorHover = false
                case "pausedHover":
                    model.pill.forcedLiveIndicator = .paused
                    model.pill.forcedLiveIndicatorHover = true
                default:
                    model.pill.forcedLiveIndicator = nil
                    model.pill.forcedLiveIndicatorHover = false
                }
            }
            if let capturable = info["captureIndicator"] {
                model.setLiveIndicatorDebugCapturable(capturable == "1")
            }
            if info["overlayPosition"] == "reset" { model.resetOverlayPosition() }
            if let health = info["health"] { model.forcedHealth = facts(health) }
            if let name = info["pill"] {
                model.pill.forcedPhase = phase(
                    name, message: info["message"], elapsed: info["elapsed"].flatMap(Int.init),
                    preview: info["preview"])
                if let level = info["level"].flatMap(Float.init) { model.pill.show(level: min(max(level, 0), 1)) }
            }
            if let reduce = info["reduceMotion"] {
                model.pill.forcedReduceMotion = reduce == "system" ? nil : reduce == "1"
            }
            if let step = info["onboarding"] {
                if step == "reset" {
                    model.settings.onboarding = OnboardingProgress()
                } else if let step = OnboardingStep(rawValue: step) {
                    model.showOnboarding(step: step)
                }
            }
            if let transcript = info["history"] { _ = model.history.history.record(transcript) }
            if let appearance = info["appearance"] {
                model.settings.values.appearance = AppearanceChoice(storedValue: appearance)
            }
            switch info["window"] {
            case "main": model.openMain(MainPage(name: info["page"]))
            case "onboarding": model.openOnboarding()
            case "close":
                model.windows.close(.main)
                model.windows.close(.onboarding)
            default: break
            }
            if info["summary"] == "fixture" { model.studio.generateFixtureSummary() }
            switch info["session"] {
            case "start":
                model.controller.handle(.reset)
                model.controller.handle(.startRequested)
            case "lock": model.pill.lockRecording(state: model.controller.state)
            case "stop": model.controller.handle(.stopRequested)
            case "cancel": model.controller.handle(.cancelRequested)
            default: break
            }
        }

        private static func phase(_ name: String, message: String?, elapsed: Int?, preview: String?) -> PillPhase? {
            switch name {
            case "resting": .resting
            case "recording": .recording(handsFree: false)
            case "handsFree": .recording(handsFree: true)
            case "processing": .processing
            case "inserted": .inserted
            case "cancelled": .cancelled
            case "nothingHeard": .nothingHeard
            case "error": .error(PillAlert(message: message ?? "Insertion failed"))
            case "attention":
                .attention(PillAlert(message: message ?? "No microphone found", fix: .openSoundInputSettings))
            case "meetingRecording":
                .meetingRecording(elapsedSeconds: elapsed ?? 258, livePreview: preview)
            case "meetingRecordingPreview":
                .meetingRecording(
                    elapsedSeconds: elapsed ?? 258,
                    livePreview: preview ?? "…we should ship the meeting overlay behind a toggle first.")
            case "meetingPaused":
                .meetingPaused(elapsedSeconds: elapsed ?? 258)
            case "meetingSaving":
                .meetingSaving(status: message ?? "Transcribing…")
            default: nil
            }
        }

        private static func facts(_ list: String) -> HealthFacts? {
            guard list != "live" else { return nil }
            var facts = HealthFacts()
            for item in list.split(separator: ",") {
                switch item {
                case "microphoneDenied": facts.microphone = .denied
                case "microphoneMissing": facts.hasMicrophone = false
                case "accessibilityMissing": facts.hotkey = .missing
                case "modelFailed":
                    facts.engine = .failed(
                        message: ModelStoreError.downloadFailed(file: "Encoder.mlmodelc", reason: "offline").message)
                case "modelDownloading":
                    facts.engine = .preparing(
                        progress: ModelInstallProgress(
                            phase: .downloading, completedByteCount: 181_000_000, totalByteCount: 483_105_645))
                default: break
                }
            }
            return facts
        }
    }

    /// Plays an audio file as the microphone: levels arrive in real time while "recording", and
    /// stopping returns the part of the file that had played. Enabled by the environment variable
    /// `REECHO_DEBUG_AUDIO` holding the path of an audio file.
    final class FileRecordingSource: RecordingSource, @unchecked Sendable {
        private let samples: [Float]
        private let sampleRate: Double
        private let lock = NSLock()
        private var startedAt: Date?
        private var timer: (any DispatchSourceTimer)?

        static func fromEnvironment() -> FileRecordingSource? {
            guard let path = ProcessInfo.processInfo.environment["REECHO_DEBUG_AUDIO"],
                let file = try? AVAudioFile(forReading: URL(fileURLWithPath: path)),
                let buffer = AVAudioPCMBuffer(
                    pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
                (try? file.read(into: buffer)) != nil
            else { return nil }
            return FileRecordingSource(
                samples: PCMBuffer.monoSamples(buffer), sampleRate: file.processingFormat.sampleRate)
        }

        init(samples: [Float], sampleRate: Double) {
            self.samples = samples
            self.sampleRate = sampleRate
        }

        func startRecording(onLevel: @escaping @Sendable (AudioLevel) -> Void) throws {
            lock.lock()
            defer { lock.unlock() }
            let start = Date()
            startedAt = start
            let block = Int(sampleRate / 30)
            let timer = DispatchSource.makeTimerSource(queue: .global(qos: .userInteractive))
            timer.schedule(deadline: .now(), repeating: 1.0 / 30)
            timer.setEventHandler { [samples, sampleRate] in
                let position = Int(Date().timeIntervalSince(start) * sampleRate)
                let end = min(samples.count, position + block)
                onLevel(AudioLevel(samples: position < end ? samples[position..<end] : []))
            }
            timer.resume()
            self.timer = timer
        }

        func stopRecording() -> PipelinePayload? {
            lock.lock()
            defer { lock.unlock() }
            timer?.cancel()
            timer = nil
            guard let start = startedAt else { return nil }
            startedAt = nil
            let played = min(samples.count, Int(Date().timeIntervalSince(start) * sampleRate))
            return PipelinePayload(samples: Array(samples[..<played]), sampleRate: sampleRate)
        }
    }
#endif

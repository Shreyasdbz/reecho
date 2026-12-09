// AppModel.swift
// Wires the app together: the hotkey listener and recorder to the dictation
// controller, and the controller's transitions to the pill, the sounds and
// setup. Also gathers the facts for the health checks and runs their fixes.
// Wiring only; the decisions are in ReechoCore.

import AVFoundation
import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Observation
import ReechoCore
import ReechoLlama
import SwiftUI
import os

@MainActor
@Observable
final class AppModel {
    let controller: DictationController
    /// Text insertion and the debug sample items.
    let insertion: InsertionWiring
    /// The transcript history and its settings.
    let history: HistoryWiring
    let dictionary: DictionaryWiring
    let snippetSync: SpokenSnippetSync
    let settings: AppSettings
    let pipelinePreferences: DictationPipelinePreferences
    let appFormatting: AppFormatting
    let engineHost: EngineHost
    let pill = PillModel()
    let libraryLocation: StudioLibraryLocation
    let studio: StudioModel
    private var isRecordingShortcut = false
    let microphoneCheck: MicrophoneCheck
    let updates = AppUpdates()

    /// Whether the system lets the app see global key events. Rechecked
    /// continuously, because the user or an OS update can revoke it.
    private var requestedGlobalKeys = false
    private(set) var hotkeyPermission = HotkeyPermissionState.missing
    /// Microphone access and presence, rechecked with the hotkey permission.
    private(set) var microphonePermission = PermissionStatus.notDetermined
    private(set) var hasMicrophone = true

    /// The page the main window shows.
    var mainPage = MainPage.restored(from: UserDefaults.standard.string(forKey: "mainWindow.destination")) {
        didSet { UserDefaults.standard.set(mainPage.rawValue, forKey: "mainWindow.destination") }
    }
    var showsMeetingSetup = false
    /// Set by the floating meeting overlay so Studio opens directly on the active live note.
    var openLiveStudioRequested = false

    /// Setup, while its window is open.
    private(set) var onboarding: OnboardingFlow
    private(set) var isOnboardingOpen = false
    var showsQuickGuideTour = false
    /// What the user has done on the last setup step.
    private(set) var hotkeyPressedInSetup = false
    private(set) var dictatedInSetup = false

    #if DEBUG
        /// Set by the debug hook to show a health state this Mac is not in.
        var forcedHealth: HealthFacts?
    #endif

    @ObservationIgnored let windows = WindowPresenter()
    @ObservationIgnored private let listener: HotkeyListener
    // Preparing output on a duplex audio device can prompt for microphone access.
    @ObservationIgnored private lazy var sounds = SoundPlayer()
    @ObservationIgnored private let haptics = HapticPlayer()
    @ObservationIgnored private var pillPanel: PillPanel?
    @ObservationIgnored private var targetProcessingPanel: TargetProcessingPanel?
    @ObservationIgnored private var targetProcessingTask: Task<Void, Never>?
    @ObservationIgnored private var targetFocusRevision = 0
    private(set) var isTargetProcessingIndicatorVisible = false
    @ObservationIgnored private var liveIndicatorPanel: LiveIndicatorPanel?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private let log = Logger(subsystem: "app.reecho.mac", category: "session")
    #if DEBUG
        @ObservationIgnored private var interfaceDebug: InterfaceDebug?
        /// A recording read from a file stands in for the microphone (see InterfaceDebug.swift).
        @ObservationIgnored private let usesRecordedAudio: Bool
    #endif

    init(engineHost: EngineHost) {
        let settings = AppSettings()
        let wiring = InsertionWiring(settings: settings)
        let history = HistoryWiring(settings: settings)
        let dictionary = DictionaryWiring()
        let snippets = SpokenSnippetStore(
            url: URL.applicationSupportDirectory.appending(path: "Reecho/Snippets/snippets.json"))
        self.snippetSync = SpokenSnippetSync(store: snippets)
        var source: any RecordingSource = MicrophoneRecorder()
        #if DEBUG
            let recorded = FileRecordingSource.fromEnvironment()
            usesRecordedAudio = recorded != nil
            if let recorded { source = recorded }
        #endif
        let capture = RecorderCapture(source: source)
        let preferences = DictationPipelinePreferences()
        self.pipelinePreferences = preferences
        let appFormatting = AppFormatting()
        self.appFormatting = appFormatting
        let studioTranscriber = engineHost.transcriber(
            language: { DictationLanguage.current }, vocabulary: dictionary.store)
        let libraryLocation = StudioLibraryLocation()
        dictionary.attachLibrary(libraryLocation)
        self.libraryLocation = libraryLocation
        let studio = StudioModel(
            transcriber: studioTranscriber, canPreview: { engineHost.status == .ready },
            makesAutomaticSummaries: { settings.values.automaticSummaries },
            library: { try libraryLocation.requireLibrary() })
        self.studio = studio
        let cleanupProvider: (any CleanupProvider)?
        if DictationPipelinePreferences.exposesCleanup {
            let installedModel = studio.summaries.fallback.provider
            cleanupProvider = LlamaCleanupProvider(verifiedModel: { installedModel.verifiedModelURL })
        } else {
            cleanupProvider = nil
        }
        let transcriber = engineHost.transcriber(
            language: { DictationLanguage.current }, vocabulary: dictionary.store, snippets: snippets,
            formatter: { appFormatting.currentStyle.formatter },
            cleanupProvider: cleanupProvider,
            settings: { preferences.settings }, onReports: { preferences.show($0) })
        settings.onAutomaticSummariesDisabled = { [weak studio] in studio?.summaries.cancelAutomatic() }
        let controller = DictationController(
            capture: capture,
            transcriber: transcriber,
            inserter: wiring.chain,
            history: history.history
        )
        capture.onRecording = { recording in Task { await controller.process(recording: recording) } }
        controller.onCaptureStarted = { appFormatting.snapshot() }
        // The start sound plays as recording starts; the part of the recording it could be in is cut.
        capture.leadIn = {
            SoundDesign.recordingLeadIn(soundsEnabled: settings.soundsEnabled && settings.values.soundVolume > 0)
        }
        wiring.connect(to: controller, history: history.history)
        self.insertion = wiring
        self.history = history
        self.dictionary = dictionary
        self.settings = settings
        self.engineHost = engineHost
        self.microphoneCheck = MicrophoneCheck(engine: { engineHost.engine })
        self.onboarding = OnboardingFlow(progress: settings.onboarding)
        let (events, continuation) = AsyncStream.makeStream(of: (events: [DictationEvent], locks: Bool).self)
        let (pastes, pasteContinuation) = AsyncStream.makeStream(of: Void.self)
        let (removals, removalContinuation) = AsyncStream.makeStream(of: Void.self)
        let listener = HotkeyListener(
            configuration: settings.hotkeyConfiguration,
            onEvents: { continuation.yield(($0, $1)) },
            onPasteLast: { pasteContinuation.yield() },
            onTapRemoved: { removalContinuation.yield() }
        )
        self.controller = controller
        self.listener = listener
        settings.onHotkeyChange = { listener.update(configuration: $0) }

        studio.onBusyChange = { [weak self] in self?.audioActivityChanged() }
        microphoneCheck.onBusyChange = { [weak self] in self?.audioActivityChanged() }
        let pill = self.pill
        capture.onLevel = { level in Task { @MainActor in pill.show(level) } }
        let log = self.log
        controller.onTransition = { [weak self] transition in
            listener.sessionStateChanged(transition.to)
            self?.sessionMoved(transition)
            log.info(
                """
                \(String(describing: transition.from), privacy: .public) \
                --\(String(describing: transition.event), privacy: .public)--> \
                \(String(describing: transition.to), privacy: .public)
                """
            )
        }
        controller.onRecordedInsertion = { [weak self] outcome in
            self?.inserted(outcome)
        }
        tasks.append(
            Task { [weak self] in
                for await batch in events {
                    guard let self, !self.hasSeparateAudioSession else {
                        listener.batchApplied(sessionState: controller.state)
                        continue
                    }
                    if batch.events == [.cancelRequested], pillPanel?.consumeEscapeCancelIfActive() == true {
                        listener.batchApplied(sessionState: controller.state)
                        continue
                    }
                    for event in batch.events { controller.handle(event) }
                    if batch.locks { pill.lockRecording(state: controller.state) }
                    listener.batchApplied(sessionState: controller.state)
                }
            }
        )
        tasks.append(
            Task { [weak self] in
                for await _ in pastes {
                    if self?.hasSeparateAudioSession == false { await history.history.pasteLast(through: controller) }
                }
            }
        )
        tasks.append(
            Task { [weak self] in
                for await _ in removals { self?.hotkeyTapRemoved() }
            }
        )
        // Its own short loop: an active tap whose permission was withdrawn holds up input for every
        // app until it is removed, and nothing reports the withdrawal, so it has to be looked for.
        tasks.append(
            Task { [weak self] in
                while !Task.isCancelled {
                    self?.refreshHotkeyPermission()
                    try? await Task.sleep(for: .milliseconds(500))
                }
            }
        )
        tasks.append(
            Task { [weak self] in
                while !Task.isCancelled {
                    self?.refreshMicrophone()
                    self?.pillPanel?.reposition()
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        )
        #if DEBUG
            interfaceDebug = InterfaceDebug(model: self)
        #endif
    }

    /// Shows the pill and, on first launch, setup. Called once the app has finished launching.
    func start() {
        guard pillPanel == nil else { return }
        pillPanel = PillPanel(model: self)
        targetProcessingPanel = TargetProcessingPanel(model: self)
        liveIndicatorPanel = LiveIndicatorPanel(model: self)
        observeLiveIndicator()
        settings.applyAppearance()
        if onboarding.presentsAtLaunch {
            // The model is fetched on its setup step, after the user has read what is downloaded;
            // a setup that had already reached that step carries on at once.
            if onboarding.step >= .model { engineHost.load() }
            openOnboarding()
        } else {
            // Load the speech model at launch so the first dictation does not wait for it, and ask
            // for the microphone before the first hotkey press, which cannot wait for a prompt.
            engineHost.load()
            #if DEBUG
                if !usesRecordedAudio { requestMicrophoneForDictation() }
            #else
                requestMicrophoneForDictation()
            #endif
        }
        updates.start(model: self)
    }

    private func requestMicrophoneForDictation() {
        tasks.append(Task { _ = await MicrophoneRecorder.requestPermission() })
    }

    /// Suspends global bindings while the Keys sheet is receiving shortcut input.
    func setRecordingShortcut(_ recording: Bool) {
        isRecordingShortcut = recording
        audioActivityChanged()
    }

    private var hasSeparateAudioSession: Bool { studio.isBusy || microphoneCheck.isBusy }

    var isAudioBusy: Bool { hasSeparateAudioSession || !controller.state.isResting }

    var canStartMemo: Bool {
        controller.state.isResting && !microphoneCheck.isBusy && !isOnboardingOpen && !isRecordingShortcut
    }

    var canStartStudioFromMenu: Bool {
        canStartMemo && !studio.isBusy && libraryLocation.folder != nil && !libraryLocation.opening
    }

    private func audioActivityChanged() {
        listener.suspendBindings(isRecordingShortcut || hasSeparateAudioSession)
        updates.resumeWhenReady()
    }

    // MARK: Health

    /// What the health checks look at.
    var healthFacts: HealthFacts {
        #if DEBUG
            if let forcedHealth { return forcedHealth }
        #endif
        return HealthFacts(
            microphone: microphonePermission, hasMicrophone: hasMicrophone, hotkey: hotkeyPermission,
            engine: engineHost.status, historyError: history.openError ?? history.history.lastError)
    }

    var healthIssues: [HealthIssue] { HealthReport.issues(for: healthFacts) }

    /// Runs the fix a health issue offers.
    func perform(_ fix: HealthFix) {
        switch fix {
        case .requestMicrophone:
            Task {
                _ = await MicrophoneRecorder.requestPermission()
                refreshMicrophone()
            }
        case .openMicrophoneSettings:
            openSystemSettings("com.apple.preference.security?Privacy_Microphone")
        case .openSoundInputSettings:
            openSystemSettings("com.apple.preference.sound?input")
        case .openAccessibilitySettings:
            requestedGlobalKeys = true
            openSystemSettings("com.apple.preference.security?Privacy_Accessibility")
        case .requestAccessibility:
            requestedGlobalKeys = true
            requestHotkeyPermission()
        case .retryModel:
            engineHost.load()
        }
    }

    private func openSystemSettings(_ pane: String) {
        guard let url = URL(string: "x-apple.systempreferences:\(pane)") else { return }
        NSWorkspace.shared.open(url)
    }

    private func refreshMicrophone() {
        #if DEBUG
            if usesRecordedAudio {
                (microphonePermission, hasMicrophone) = (.granted, true)
                return
            }
        #endif
        let permission: PermissionStatus =
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .authorized: .granted
            case .notDetermined: .notDetermined
            default: .denied
            }
        let present = permission == .granted && MicrophoneRecorder.hasInputDevice
        if permission != microphonePermission {
            microphonePermission = permission
            if permission == .granted { _ = sounds }
        }
        if present != hasMicrophone { hasMicrophone = present }
    }

    // MARK: Pill

    var pillPhase: PillPhase {
        pill.phase(
            state: controller.state, health: healthIssues, meeting: studio.meetingOverlayState(),
            meetingOverlayEnabled: settings.values.meetingOverlayEnabled)
    }

    /// Whether the recording under way runs with no key held; the menu bar item shows a lock.
    var isDictationHandsFree: Bool { pillPhase == .recording(handsFree: true) }

    /// Visibility and live state for the right-edge recording indicator.
    var liveIndicatorState: StudioRecordingIndicatorState {
        #if DEBUG
            if let forced = pill.forcedLiveIndicator { return forced }
        #endif
        return StudioRecordingIndicatorState.resolve(
            meeting: studio.meetingOverlayState(),
            indicatorEnabled: settings.values.studioRecordingIndicatorEnabled,
            meetingOverlayEnabled: settings.values.meetingOverlayEnabled,
            meetingOverlayMinimized: pill.isMeetingOverlayMinimized)
    }

    var isPillVisible: Bool {
        let meeting = studio.meetingOverlayState()
        let meetingOverlayActive =
            settings.values.meetingOverlayEnabled && meeting != .inactive
            && (!pill.isMeetingOverlayMinimized || { if case .saving = meeting { true } else { false } }())
        if !meetingOverlayActive, hasSeparateAudioSession { return false }
        return PillVisibility.isVisible(
            onboardingCompleted: settings.onboarding.completed, onboardingStep: isOnboardingOpen ? onboarding.step : nil
        )
            && pill.isVisible(
                settings.pillVisibility, state: controller.state, health: healthIssues,
                meeting: meeting, meetingOverlayEnabled: settings.values.meetingOverlayEnabled)
    }

    /// A click on the pill outside its buttons: starts a hands-free dictation at rest, opens Studio
    /// during a meeting, or dismisses a message.
    func pillClicked() {
        switch pillPhase {
        case .meetingRecording, .meetingPaused, .meetingSaving:
            openStudioFromOverlay()
        case .resting:
            guard !hasSeparateAudioSession else { return }
            controller.handle(.reset)
            if controller.handle(.startRequested) { pill.recordingStartedFromPill() }
        case .error, .nothingHeard:
            guard !hasSeparateAudioSession else { return }
            pill.dismiss()
            controller.handle(.reset)
        case .recording, .processing, .inserted, .cancelled, .attention:
            break
        }
    }

    /// Collapses the expanded meeting overlay into the right-edge live recording indicator.
    func minimizeMeetingOverlay() {
        pill.isMeetingOverlayMinimized = true
        liveIndicatorPanel?.syncVisibilityAndPosition()
    }

    /// Handles a click on the right-edge live recording indicator: restores the minimized
    /// meeting overlay if it was collapsed from one, otherwise opens the active note in Studio.
    func liveIndicatorClicked() {
        switch StudioRecordingIndicatorState.clickAction(
            meetingOverlayEnabled: settings.values.meetingOverlayEnabled,
            meetingOverlayMinimized: pill.isMeetingOverlayMinimized
        ) {
        case .restoreMeetingOverlay:
            pill.isMeetingOverlayMinimized = false
            liveIndicatorPanel?.syncVisibilityAndPosition()
        case .openStudio:
            openStudioFromOverlay()
        }
    }

    func dragLiveIndicatorChanged() {
        liveIndicatorPanel?.dragChanged()
    }

    func dragLiveIndicatorEnded() {
        liveIndicatorPanel?.dragEnded()
    }

    func resetLiveIndicatorPosition() {
        liveIndicatorPanel?.resetPosition()
    }

    #if DEBUG
        func setLiveIndicatorDebugCapturable(_ capturable: Bool) {
            liveIndicatorPanel?.setDebugCapturable(capturable)
        }
    #endif

    private func observeLiveIndicator() {
        withObservationTracking {
            let state = self.liveIndicatorState
            let meeting = self.studio.meetingOverlayState()
            if case .inactive = meeting, self.pill.isMeetingOverlayMinimized {
                self.pill.isMeetingOverlayMinimized = false
            } else if case .saving = meeting, self.pill.isMeetingOverlayMinimized {
                self.pill.isMeetingOverlayMinimized = false
            }
            _ = state
            self.liveIndicatorPanel?.syncVisibilityAndPosition()
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.observeLiveIndicator()
            }
        }
    }

    /// Brings the main window forward to Studio's active live note from the floating meeting overlay.
    func openStudioFromOverlay() {
        if studio.liveTitle != nil { openLiveStudioRequested = true }
        openMain(.studio)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func dragOverlayChanged(reduceMotion: Bool) {
        pillPanel?.dragChanged(reduceMotion: reduceMotion)
    }

    func dragOverlayEnded() {
        pillPanel?.dragEnded()
    }

    func resetOverlayPosition() {
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        pillPanel?.resetAllPositions(animated: !reduceMotion)
    }

    func playOverlayResetHaptic() {
        if settings.values.hapticsEnabled { haptics.play(.alignment) }
    }

    private func sessionMoved(_ transition: DictationTransition) {
        updates.resumeWhenReady()
        let capturesAudio = controller.capturesAudio
        pill.apply(transition, mode: settings.hotkeyMode, capturesAudio: capturesAudio)
        if TargetProcessingFeedback.isActive(in: transition.to) {
            if !TargetProcessingFeedback.isActive(in: transition.from) {
                followProcessingTarget()
            }
        } else {
            targetProcessingTask?.cancel()
            targetProcessingTask = nil
            targetProcessingPanel?.endSession()
            isTargetProcessingIndicatorVisible = false
        }
        if settings.soundsEnabled, let cue = SoundPlan.cue(for: transition, capturesAudio: capturesAudio) {
            sounds.play(cue, volume: settings.values.soundVolume)
        }
        if settings.values.hapticsEnabled,
            let pattern = HapticPlan.pattern(for: transition, capturesAudio: capturesAudio)
        {
            haptics.play(pattern)
        }
        if transition.to == .recording {
            pillPanel?.reposition()
            if isOnboardingOpen, onboarding.step == .tryIt, capturesAudio { hotkeyPressedInSetup = true }
        }
    }

    func processingTargetMayHaveChanged() {
        targetFocusRevision += 1
        targetProcessingPanel?.hide()
        isTargetProcessingIndicatorVisible = false
    }

    private func followProcessingTarget() {
        guard let targetProcessingPanel else { return }
        targetProcessingPanel.beginSession()
        targetProcessingTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let revision = targetFocusRevision
                let bounds =
                    isPillVisible && pillPhase == .processing
                    ? await insertion.processingAccessibility.processingTargetBounds() : nil
                guard !Task.isCancelled else { return }
                if revision == targetFocusRevision {
                    renderProcessingTarget(bounds)
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private func renderProcessingTarget(_ bounds: ProcessingTargetBounds?) {
        let screens = NSScreen.screens
        let top = screens.first?.frame.maxY ?? 0
        func appKitRect(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height)
        }
        let safe =
            bounds.map {
                $0.pid == NSWorkspace.shared.frontmostApplication?.processIdentifier && !IsSecureEventInputEnabled()
            } ?? false
        let feedback = TargetProcessingFeedback.resolve(
            state: controller.state, indicatorVisible: isPillVisible && pillPhase == .processing,
            safe: safe, caret: bounds?.caret.map(appKitRect), field: bounds.map { appKitRect($0.field) },
            window: bounds.map { appKitRect($0.window) }, visibleFrames: screens.map(\.visibleFrame))
        if case .target(let origin) = feedback {
            targetProcessingPanel?.show(at: origin)
            isTargetProcessingIndicatorVisible = true
        } else {
            targetProcessingPanel?.hide()
            isTargetProcessingIndicatorVisible = false
        }
    }

    private func inserted(_ outcome: InsertionOutcome) {
        if isOnboardingOpen, let app = Bundle.main.bundleIdentifier,
            onboarding.acceptsPracticeInsertion(outcome, appBundleIdentifier: app)
        {
            dictatedInSetup = true
        }
    }

    /// Opens the main window on a page. Closing it ends a microphone test that is still recording.
    func openMain(_ page: MainPage? = nil) {
        if let page { mainPage = page }
        windows.show(.main, model: self) { [weak self] in
            self?.microphoneCheck.cancel()
            self?.studio.readAloud.stop()
            self?.showsQuickGuideTour = false
        }
    }

    func startMemoFromMenu(speakers: Bool) {
        guard canStartStudioFromMenu else { return }
        openMain(.studio)
        studio.start(speakers: speakers)
    }

    func openMeetingSetup() {
        guard canStartStudioFromMenu else { return }
        openMain(.studio)
        showsMeetingSetup = true
    }

    /// Plays a cue and its haptic from the Sounds page, whatever the switches say, so they can be judged.
    func preview(_ cue: SoundCue) {
        sounds.play(cue, volume: settings.values.soundVolume)
    }

    func preview(_ pattern: HapticPattern) {
        haptics.play(pattern)
    }

    // MARK: Setup

    var onboardingFacts: OnboardingFacts {
        OnboardingFacts(health: healthFacts, hotkeyPressed: hotkeyPressedInSetup, dictated: dictatedInSetup)
    }

    /// Opens setup where it stopped, or at the first thing that needs attention.
    func openOnboarding() {
        refreshMicrophone()
        hotkeyPressedInSetup = false
        dictatedInSetup = false
        onboarding = OnboardingFlow(progress: settings.onboarding)
        onboarding.resume(facts: onboardingFacts)
        isOnboardingOpen = true
        stepChanged()
        windows.show(.onboarding, model: self) { [weak self] in
            self?.isOnboardingOpen = false
            self?.updates.resumeWhenReady()
        }
    }

    /// The primary button of the step on screen.
    func onboardingPrimaryAction() {
        switch onboarding.action(facts: onboardingFacts) {
        case .fix(let fix): perform(fix)
        case .wait: break
        case .next, .finish:
            let completed = onboarding.advance(facts: onboardingFacts)
            stepChanged()
            if completed { showGuideAfterSetup() }
        }
    }

    func onboardingBack() {
        onboarding.back()
        stepChanged()
    }

    func onboardingSkipTest() {
        guard onboarding.skipTest() else { return }
        stepChanged()
        showGuideAfterSetup()
    }

    private func showGuideAfterSetup() {
        showsQuickGuideTour = true
        openMain(.guide)
        windows.close(.onboarding)
        windows.focus(.main)
    }

    #if DEBUG
        func showOnboarding(step: OnboardingStep) {
            if !isOnboardingOpen { openOnboarding() }
            onboarding = OnboardingFlow(
                progress: OnboardingProgress(completed: settings.onboarding.completed, step: step))
            stepChanged()
        }
    #endif

    private func stepChanged() {
        settings.onboarding = onboarding.progress
        if onboarding.step >= .model { engineHost.load() }
    }

    /// Inserts the most recent transcript again into whatever has focus.
    /// - Parameter delay: Time for the menu to close and focus to return to the app underneath.
    func pasteLast(after delay: Duration = .milliseconds(300)) {
        Task {
            try? await Task.sleep(for: delay)
            guard !hasSeparateAudioSession else { return }
            await history.history.pasteLast(through: controller)
        }
    }

    /// Returns focus to the other app before using the normal dictation insertion chain.
    func reinsertFromHistory(_ entry: HistoryEntry) {
        guard !isAudioBusy else { return }
        windows.close(.main)
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            if !isAudioBusy, let app = NSWorkspace.shared.frontmostApplication,
                app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
                let outcome = await controller.reinsert(transcript: entry.text, entry: entry.id)
            {
                if outcome.isInserted { return }
                history.reinsertionError = outcome.failureReason ?? "The focused app didn’t accept the transcript."
            } else {
                history.reinsertionError = "Switch to an app with a text field and try again, or copy the transcript."
            }
            openMain(.history)
        }
    }

    /// Asks the system for initial hotkey permissions during setup.
    func requestHotkeyPermission() {
        CGRequestListenEventAccess()
        let prompt = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        AXIsProcessTrustedWithOptions(prompt)
        refreshHotkeyPermission()
    }

    /// Brings the event tap in line with what the system allows now: removes it the moment its
    /// permission is gone, installs it again when the permission is back. See `HotkeyTapPolicy`.
    private func refreshHotkeyPermission() {
        guard
            onboarding.progress.canProbeGlobalKeys(
                requested: requestedGlobalKeys, alreadyTrusted: hotkeyPermission != .missing || AXIsProcessTrusted()
            )
        else { return }
        let actual: HotkeyPermissionState
        switch HotkeyTapPolicy.action(installed: hotkeyPermission, access: HotkeyListener.probeAccess()) {
        case .keep: return
        case .remove: actual = .missing
        case .install: actual = listener.start()
        }
        if actual == .missing { hotkeyTapRemoved() }
        if actual != hotkeyPermission {
            log.info("hotkey permission: \(String(describing: actual), privacy: .public)")
        }
        hotkeyPermission = actual
    }

    /// The tap is gone, or has to go: without it the release of the hotkey would never arrive.
    private func hotkeyTapRemoved() {
        listener.stop()
        // Do not leave a recording running. A dictation that has already stopped needs no key and
        // goes on to its text.
        if controller.state == .recording { controller.handle(.cancelRequested) }
        if hotkeyPermission != .missing {
            log.info("hotkey permission: missing")
            hotkeyPermission = .missing
        }
    }
}

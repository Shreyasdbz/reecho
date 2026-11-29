// PillTests.swift
// What the pill shows for each session state, transition and health issue,
// and the sizes, motion and waveform that go with it.

import Testing

@testable import ReechoCore

@Suite struct PillTests {
    private func move(
        _ presenter: inout PillPresenter, _ from: DictationState, _ event: DictationEvent, _ to: DictationState,
        mode: HotkeyMode = .pushToTalk, capturesAudio: Bool = true, at time: Double = 0
    ) {
        presenter.apply(
            DictationTransition(from: from, event: event, to: to), mode: mode, capturesAudio: capturesAudio, at: time)
    }

    @Test func followsASuccessfulDictation() {
        var pill = PillPresenter()
        #expect(pill.phase(state: .idle, at: 0) == .resting)
        move(&pill, .idle, .startRequested, .recording)
        #expect(pill.phase(state: .recording, at: 0) == .recording(handsFree: false))
        move(&pill, .recording, .stopRequested, .processing)
        #expect(pill.phase(state: .processing, at: 1) == .processing)
        #expect(pill.phase(state: .inserting, at: 1) == .processing)
        #expect(pill.nextChange(after: 1) == nil)
        move(&pill, .inserting, .insertionFinished, .idle, at: 2)
        #expect(pill.phase(state: .idle, at: 2.5) == .inserted)
        #expect(pill.nextChange(after: 2.5) == 2 + pill.timing.inserted)
        #expect(pill.phase(state: .idle, at: 2 + pill.timing.inserted) == .resting)
        // The clock is asked for once more, when the linger of a pill shown only while dictating ends.
        #expect(pill.nextChange(after: 4) == 2 + pill.timing.linger)
        #expect(pill.nextChange(after: 2 + pill.timing.linger) == nil)
    }

    @Test func toggleModeAndPillClicksAreHandsFree() {
        var pill = PillPresenter()
        move(&pill, .idle, .startRequested, .recording, mode: .toggle)
        #expect(pill.phase(state: .recording, at: 0) == .recording(handsFree: true))
        move(&pill, .idle, .startRequested, .recording)
        #expect(pill.phase(state: .recording, at: 0) == .recording(handsFree: false))
        pill.recordingStartedFromPill()
        #expect(pill.phase(state: .recording, at: 0) == .recording(handsFree: true))
    }

    @Test func aDoublePressLocksTheRecordingUnderWay() {
        var pill = PillPresenter()
        move(&pill, .idle, .startRequested, .recording)
        pill.recordingLocked()
        #expect(pill.phase(state: .recording, at: 0) == .recording(handsFree: true))
        // The lock ends with its recording.
        move(&pill, .recording, .stopRequested, .processing)
        move(&pill, .idle, .startRequested, .recording)
        #expect(pill.phase(state: .recording, at: 0) == .recording(handsFree: false))
    }

    @Test func alwaysVisibleByDefault() {
        var pill = PillPresenter()
        #expect(pill.isVisible(.always, state: .idle, at: 0))
        move(&pill, .inserting, .insertionFinished, .idle, at: 2)
        #expect(pill.isVisible(.always, state: .idle, at: 100))
    }

    @Test func shownOnlyWhileDictatingAndThreeSecondsAfter() {
        var pill = PillPresenter()
        #expect(pill.timing.linger == 3)
        #expect(!pill.isVisible(.whileDictating, state: .idle, at: 0))
        move(&pill, .idle, .startRequested, .recording, at: 10)
        #expect(pill.isVisible(.whileDictating, state: .recording, at: 10))
        move(&pill, .recording, .stopRequested, .processing, at: 20)
        #expect(pill.isVisible(.whileDictating, state: .processing, at: 20))
        #expect(pill.isVisible(.whileDictating, state: .inserting, at: 21))
        #expect(pill.nextChange(after: 21) == nil)
        move(&pill, .inserting, .insertionFinished, .idle, at: 22)
        // The check mark, then the resting capsule, then nothing.
        #expect(pill.phase(state: .idle, at: 22.5) == .inserted)
        #expect(pill.isVisible(.whileDictating, state: .idle, at: 22.5))
        #expect(pill.phase(state: .idle, at: 24) == .resting)
        #expect(pill.isVisible(.whileDictating, state: .idle, at: 24.9))
        #expect(pill.nextChange(after: 24) == 25)
        #expect(!pill.isVisible(.whileDictating, state: .idle, at: 25))
        #expect(pill.nextChange(after: 25) == nil)
    }

    @Test func lingersAfterACancelToo() {
        var pill = PillPresenter()
        move(&pill, .recording, .cancelRequested, .idle, at: 5)
        #expect(pill.isVisible(.whileDictating, state: .idle, at: 7.9))
        #expect(!pill.isVisible(.whileDictating, state: .idle, at: 8))
    }

    @Test func aHiddenPillStillShowsFailuresAndAttention() {
        var pill = PillPresenter()
        // A blocking health issue appears with no dictation at all, and goes when it is fixed.
        #expect(pill.isVisible(.whileDictating, state: .idle, health: [.microphoneMissing], at: 0))
        #expect(pill.isVisible(.whileDictating, state: .idle, health: [.microphoneMissing], at: 1000))
        #expect(!pill.isVisible(.whileDictating, state: .idle, health: [.historyNotSaved(reason: "full")], at: 0))
        // A failure outlasts the linger: it stays for as long as the error is shown.
        move(&pill, .processing, .failure(reason: "Engine crashed"), .failed(reason: "Engine crashed"), at: 10)
        #expect(pill.isVisible(.whileDictating, state: .failed(reason: "Engine crashed"), at: 15.9))
        #expect(!pill.isVisible(.whileDictating, state: .failed(reason: "Engine crashed"), at: 16))
        // Acknowledging the failure is not a dictation ending: it does not bring the pill back.
        move(&pill, .failed(reason: "Engine crashed"), .reset, .idle, at: 30)
        #expect(!pill.isVisible(.whileDictating, state: .idle, at: 30))
    }

    @Test func showsCancelAndNothingHeardBriefly() {
        var pill = PillPresenter()
        move(&pill, .recording, .cancelRequested, .idle, at: 10)
        #expect(pill.phase(state: .idle, at: 10.1) == .cancelled)
        #expect(pill.phase(state: .idle, at: 11) == .resting)
        move(&pill, .processing, .cancelRequested, .idle, at: 20)
        #expect(pill.phase(state: .idle, at: 21) == .nothingHeard)
        pill.dismiss()
        #expect(pill.phase(state: .idle, at: 21) == .resting)
    }

    @Test func aSessionWithoutARecordingShowsNoCancel() {
        var pill = PillPresenter()
        move(&pill, .processing, .cancelRequested, .idle, capturesAudio: false)
        #expect(pill.phase(state: .idle, at: 0) == .resting)
        move(&pill, .inserting, .insertionFinished, .idle, capturesAudio: false)
        #expect(pill.phase(state: .idle, at: 0) == .inserted)
    }

    @Test func aFailureShowsUntilItTimesOutOrIsReset() {
        var pill = PillPresenter()
        let reason = "Insertion failed: the text is on the clipboard. Paste it with Command-V"
        move(&pill, .inserting, .failure(reason: reason), .failed(reason: reason), at: 5)
        #expect(
            pill.phase(state: .failed(reason: reason), at: 6)
                == .error(PillAlert(message: "Insertion failed")))
        #expect(pill.phase(state: .failed(reason: reason), at: 5 + pill.timing.error) == .resting)
        move(&pill, .inserting, .failure(reason: reason), .failed(reason: reason), at: 20)
        move(&pill, .failed(reason: reason), .reset, .idle, at: 21)
        #expect(pill.phase(state: .idle, at: 21) == .resting)
    }

    @Test func aFailureExplainedByHealthOffersTheFix() {
        var pill = PillPresenter()
        move(&pill, .idle, .failure(reason: "No microphone found"), .failed(reason: "No microphone found"))
        let phase = pill.phase(state: .failed(reason: "No microphone found"), health: [.microphoneMissing], at: 1)
        #expect(phase == .error(PillAlert(message: "No microphone found", fix: .openSoundInputSettings)))
    }

    @Test func blockingHealthShowsAtRestOnly() {
        let pill = PillPresenter()
        let health: [HealthIssue] = [.historyNotSaved(reason: "full"), .accessibilityMissing]
        #expect(
            pill.phase(state: .idle, health: health, at: 0)
                == .attention(
                    PillAlert(
                        message: "Enable Reecho in Accessibility, or use + to add it.", fix: .openAccessibilitySettings)
                ))
        #expect(pill.phase(state: .recording, health: health, at: 0) == .recording(handsFree: false))
        #expect(pill.phase(state: .idle, health: [.historyNotSaved(reason: "full")], at: 0) == .resting)
    }

    @Test func shortensLongReasons() {
        #expect(PillPresenter.short("") == "Dictation failed")
        #expect(PillPresenter.short("Short. Then more") == "Short")
        let long = PillPresenter.short(String(repeating: "word ", count: 20))
        #expect(long.count <= 44)
        #expect(long.hasSuffix("…"))
    }

    @Test func phasesHaveNamesAndSizes() {
        let alert = PillAlert(message: "No microphone found", fix: .openSoundInputSettings)
        let phases: [PillPhase] = [
            .resting, .recording(handsFree: false), .recording(handsFree: true), .processing, .inserted, .cancelled,
            .nothingHeard, .error(alert), .attention(alert),
        ]
        #expect(
            phases.map(\.name) == [
                "resting", "recording", "handsFree", "processing", "inserted", "cancelled", "nothingHeard", "error",
                "attention",
            ])
        for phase in phases {
            let size = PillSize.size(for: phase)
            #expect(size.width <= PillSize.maximum.width)
            #expect(size.height <= PillSize.maximum.height)
        }
        #expect(PillSize.size(for: .resting, hovered: true).width > PillSize.size(for: .resting).width)
        #expect(
            PillSize.size(for: .recording(handsFree: true)).width
                > PillSize.size(for: .recording(handsFree: false)).width)
        #expect(
            PillSize.size(for: .error(alert)).width
                > PillSize.size(for: .error(PillAlert(message: alert.message))).width)
        let longest = PillAlert(message: String(repeating: "m", count: 200), fix: .retryModel)
        #expect(PillSize.size(for: .attention(longest)).width <= PillSize.maximum.width)
    }

    @Test func hiddenUntilSetupIsDoneExceptForTheTest() {
        #expect(PillVisibility.isVisible(onboardingCompleted: true, onboardingStep: nil))
        #expect(PillVisibility.isVisible(onboardingCompleted: false, onboardingStep: .tryIt))
        #expect(!PillVisibility.isVisible(onboardingCompleted: false, onboardingStep: .model))
        #expect(!PillVisibility.isVisible(onboardingCompleted: false, onboardingStep: nil))
    }

    @Test func reduceMotionRemovesMovement() {
        let full = PillMotion(reduceMotion: false)
        let reduced = PillMotion(reduceMotion: true)
        #expect(full.resize != nil)
        #expect(full.waveformIsLively && full.processingTravels && full.drawsCheckmark && full.shakesOnError)
        #expect(reduced.resize == nil)
        #expect(!reduced.waveformIsLively && !reduced.processingTravels)
        #expect(!reduced.drawsCheckmark && !reduced.shakesOnError)
        #expect(reduced.contentFade > 0)
    }

    @Test func waveformFollowsTheLevel() {
        let silent = Waveform.heights(level: 0, tick: 3)
        #expect(silent == [Float](repeating: Waveform.minimumHeight, count: Waveform.barCount))
        let loud = Waveform.heights(level: 1, tick: 3)
        #expect(loud.allSatisfy { $0 >= Waveform.minimumHeight && $0 <= 1 })
        #expect(loud.reduce(0, +) > silent.reduce(0, +))
        #expect(Waveform.heights(level: 0.5, tick: 1) != Waveform.heights(level: 0.5, tick: 2))
        #expect(Waveform.heights(level: 0.5, tick: 1) == Waveform.heights(level: 0.5, tick: 1))
        #expect(Waveform.heights(level: 7, tick: 0).allSatisfy { $0 <= 1 })
        #expect(Waveform.heights(level: 1, tick: 0, count: 0).isEmpty)
        #expect(Waveform.heights(level: 1, tick: 0, count: 1).count == 1)
    }

    @Test func steadyWaveformIsASymmetricArch() {
        let bars = Waveform.heights(level: 0.5, tick: 9, lively: false)
        #expect(bars == Waveform.heights(level: 0.5, tick: 10, lively: false))
        #expect(bars == bars.reversed())
        #expect(bars[4] > bars[0])
    }

    @Test func reducedMotionListeningIgnoresLevelAndTick() {
        let reduced = PillMotion(reduceMotion: true)
        let silhouette = reduced.waveformHeights(level: 0, tick: 0)
        #expect(silhouette == reduced.waveformHeights(level: 1, tick: 90))
        #expect(silhouette == silhouette.reversed())
        #expect(silhouette[4] > silhouette[0])
        let live = PillMotion(reduceMotion: false)
        #expect(live.waveformHeights(level: 0, tick: 0) != live.waveformHeights(level: 1, tick: 0))
    }

    @Test func processingHighlightTravelsOrHolds() {
        let start = PillMotion.processingOpacities(at: 0, travels: true)
        let next = PillMotion.processingOpacities(at: 1.0 / 3, travels: true)
        #expect(start.count == 3)
        #expect(start[0] == 1 && next[1] == 1)
        #expect(start.allSatisfy { (0.32...1).contains($0) })
        #expect(PillMotion.processingOpacities(at: 1, travels: true) == start)
        #expect(PillMotion.processingOpacities(at: 0.8, travels: false) == [1, 1, 1])
    }
}

// OnboardingTests.swift
// Setup: step order, when a step is satisfied, resuming, and completion.

import Testing

@testable import ReechoCore

@Suite struct OnboardingTests {
    private let fresh = OnboardingFacts(
        health: HealthFacts(microphone: .notDetermined, hotkey: .missing, engine: .preparing(progress: nil)))
    private let ready = OnboardingFacts()

    @Test func quickGuideCanBeFollowedInEitherDirection() {
        #expect(QuickGuideStep.dictation.previous == nil)
        #expect(QuickGuideStep.dictation.next == .history)
        #expect(QuickGuideStep.history.previous == .dictation)
        #expect(QuickGuideStep.history.next == .studio)
        #expect(QuickGuideStep.studio.previous == .history)
        #expect(QuickGuideStep.studio.next == nil)
    }

    @Test func stepsAreInOrder() {
        #expect(OnboardingStep.allCases == [.welcome, .microphone, .accessibility, .model, .tryIt])
        #expect(OnboardingStep.welcome.previous == nil)
        #expect(OnboardingStep.welcome.next == .microphone)
        #expect(OnboardingStep.tryIt.next == nil)
        #expect(OnboardingStep.tryIt.previous == .model)
        #expect(OnboardingStep.microphone < .model)
        for step in OnboardingStep.allCases {
            #expect(!step.title.isEmpty)
            #expect(!step.explanation.isEmpty)
        }
    }

    @Test func walksAFreshSetup() {
        var flow = OnboardingFlow()
        var facts = fresh
        #expect(flow.presentsAtLaunch)
        #expect(flow.action(facts: facts) == .next)
        let result1 = flow.advance(facts: facts)
        #expect(!result1)
        #expect(flow.step == .microphone)

        #expect(flow.action(facts: facts) == .fix(.requestMicrophone))
        let result2 = flow.advance(facts: facts)
        #expect(!result2)
        #expect(flow.step == .microphone)
        facts.health.microphone = .denied
        #expect(flow.action(facts: facts) == .fix(.openMicrophoneSettings))
        facts.health.microphone = .granted
        flow.advance(facts: facts)

        #expect(flow.action(facts: facts) == .fix(.requestAccessibility))
        facts.health.hotkey = .listenOnly
        #expect(flow.action(facts: facts) == .fix(.requestAccessibility))
        facts.health.hotkey = .granted
        flow.advance(facts: facts)

        #expect(flow.step == .model)
        #expect(flow.action(facts: facts) == .wait)
        facts.health.engine = .failed(message: "offline")
        #expect(flow.action(facts: facts) == .fix(.retryModel))
        facts.health.engine = .ready
        flow.advance(facts: facts)

        #expect(flow.step == .tryIt)
        #expect(flow.action(facts: facts) == .wait)
        let result3 = flow.advance(facts: facts)
        #expect(!result3)
        facts.dictated = true
        #expect(flow.action(facts: facts) == .finish)
        let result4 = flow.advance(facts: facts)
        #expect(result4)
        #expect(flow.progress.completed)
        #expect(!flow.presentsAtLaunch)
    }

    @Test func goesBack() {
        var flow = OnboardingFlow(progress: OnboardingProgress(step: .microphone))
        flow.back()
        flow.back()
        #expect(flow.step == .welcome)
    }

    @Test func practiceRequiresVerifiedInsertionInItsOwnEditor() {
        let app = "app.reecho.mac"
        let flow = OnboardingFlow(progress: OnboardingProgress(step: .tryIt))
        let field = OnboardingFlow.practiceFieldIdentifier
        let success = InsertionOutcome.Status.inserted(by: .accessibility, verified: true)
        let verified = InsertionOutcome(
            status: success, target: InsertionTarget(bundleIdentifier: app, focusedIdentifier: field))
        #expect(flow.acceptsPracticeInsertion(verified, appBundleIdentifier: app))
        #expect(!OnboardingFlow().acceptsPracticeInsertion(verified, appBundleIdentifier: app))
        for (status, bundle, identifier) in [
            (success, app, "another-editor"), (success, "com.example.editor", field),
            (.inserted(by: .pasteboard, verified: false), app, field), (.failed, app, field),
        ] {
            let outcome = InsertionOutcome(
                status: status, target: InsertionTarget(bundleIdentifier: bundle, focusedIdentifier: identifier))
            #expect(!flow.acceptsPracticeInsertion(outcome, appBundleIdentifier: app))
        }
    }

    @Test func resumesWhereItStopped() {
        var flow = OnboardingFlow(progress: OnboardingProgress(storedValue: "open:model"))
        var facts = ready
        facts.health.engine = .preparing(progress: nil)
        flow.resume(facts: facts)
        #expect(flow.step == .model)
    }

    @Test func resumesAtALostPermission() {
        var flow = OnboardingFlow(progress: OnboardingProgress(step: .tryIt))
        var facts = ready
        facts.health.hotkey = .missing
        flow.resume(facts: facts)
        #expect(flow.step == .accessibility)
    }

    @Test func reopeningAFinishedSetupGoesToWhatNeedsAttention() {
        var flow = OnboardingFlow(progress: OnboardingProgress(completed: true, step: .welcome))
        flow.resume(facts: ready)
        #expect(flow.step == .tryIt)
        var facts = ready
        facts.health.microphone = .denied
        flow.resume(facts: facts)
        #expect(flow.step == .microphone)
    }

    @Test func revokedAccessibilityOpensSettingsFromCompletedSetup() {
        for permission in [HotkeyPermissionState.missing, .listenOnly] {
            var facts = ready
            facts.health.hotkey = permission
            var flow = OnboardingFlow(progress: OnboardingProgress(completed: true, step: .tryIt))
            flow.resume(facts: facts)
            #expect(flow.action(facts: facts) == .fix(.openAccessibilitySettings))
        }
    }

    @Test func onlyTheTestCanBeSkipped() {
        var flow = OnboardingFlow(progress: OnboardingProgress(step: .model))
        let result5 = flow.skipTest()
        #expect(!result5)
        #expect(!flow.progress.completed)
        flow = OnboardingFlow(progress: OnboardingProgress(step: .tryIt))
        let result6 = flow.skipTest()
        #expect(result6)
        #expect(flow.progress.completed)
    }

    @Test func progressSurvivesStorage() {
        for step in OnboardingStep.allCases {
            for completed in [true, false] {
                let progress = OnboardingProgress(completed: completed, step: step)
                #expect(OnboardingProgress(storedValue: progress.storedValue) == progress)
            }
        }
        for junk in [nil, "", "done", "done:nowhere", "maybe:model", "a:b:c"] {
            #expect(OnboardingProgress(storedValue: junk) == OnboardingProgress())
        }
    }

    @Test func theTestStepSaysWhatToDoNext() {
        var facts = ready
        #expect(OnboardingFlow.tryItPrompt(facts: facts, hotkey: "fn") == "Hold fn, speak, then release.")
        #expect(OnboardingFlow.tryItPrompt(facts: facts, hotkey: "fn", mode: .toggle).contains("press it again"))
        facts.health.hasMicrophone = false
        #expect(OnboardingFlow.tryItPrompt(facts: facts, hotkey: "fn").hasPrefix("Connect a microphone"))
        #expect(OnboardingFlow.blocker(of: .tryIt, facts: facts) == .microphoneMissing)
        #expect(OnboardingFlow(progress: OnboardingProgress(step: .tryIt)).action(facts: facts) == .wait)
        facts.dictated = true
        #expect(OnboardingFlow.tryItPrompt(facts: facts, hotkey: "fn").hasPrefix("Reecho is ready"))
    }

    @Test func aNewInstallWaitsForConsentBeforeProbingGlobalKeys() {
        for step in [OnboardingStep.welcome, .microphone, .accessibility] {
            let progress = OnboardingProgress(step: step)
            #expect(!progress.canProbeGlobalKeys(requested: false, alreadyTrusted: false))
            #expect(progress.canProbeGlobalKeys(requested: true, alreadyTrusted: false))
            #expect(progress.canProbeGlobalKeys(requested: false, alreadyTrusted: true))
        }
        #expect(OnboardingProgress(step: .model).canProbeGlobalKeys(requested: false, alreadyTrusted: false))
        #expect(OnboardingProgress(completed: true).canProbeGlobalKeys(requested: false, alreadyTrusted: false))
    }

    @Test func actionsHaveTitles() {
        let actions: [OnboardingAction] = [.next, .fix(.retryModel), .wait, .finish]
        #expect(actions.map(\.title) == ["Continue", "Download Again", "Downloading…", "Done"])
        #expect(OnboardingFlow.blocker(of: .welcome, facts: fresh) == nil)
    }
}

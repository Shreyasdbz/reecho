// HealthTests.swift
// The health checks: which issues the facts produce, their order, and their fixes.

import Testing

@testable import ReechoCore

@Suite struct HealthTests {
    @Test func healthyFactsHaveNoIssues() {
        #expect(HealthReport.issues(for: HealthFacts()).isEmpty)
    }

    @Test func reportsEachProblemWithItsFix() {
        let cases: [(HealthFacts, HealthIssue, HealthFix?)] = [
            (HealthFacts(microphone: .denied), .microphoneDenied, .openMicrophoneSettings),
            (HealthFacts(microphone: .notDetermined), .microphoneNotDecided, .requestMicrophone),
            (HealthFacts(hasMicrophone: false), .microphoneMissing, .openSoundInputSettings),
            (HealthFacts(hotkey: .missing), .accessibilityMissing, .openAccessibilitySettings),
            (HealthFacts(hotkey: .listenOnly), .accessibilityLimited, .openAccessibilitySettings),
            (
                HealthFacts(engine: .failed(message: "bad checksum")), .modelUnavailable(message: "bad checksum"),
                .retryModel
            ),
            (HealthFacts(engine: .preparing(progress: nil)), .modelPreparing(.preparing(progress: nil)), nil),
            (HealthFacts(historyError: "disk full"), .historyNotSaved(reason: "disk full"), nil),
        ]
        for (facts, issue, fix) in cases {
            #expect(HealthReport.issues(for: facts) == [issue])
            #expect(issue.fix == fix)
            #expect(!issue.title.isEmpty)
            #expect(!issue.detail.isEmpty)
        }
    }

    @Test func aDeniedMicrophoneHidesTheMissingDevice() {
        #expect(HealthReport.issues(for: HealthFacts(microphone: .denied, hasMicrophone: false)) == [.microphoneDenied])
    }

    @Test func blockingIssuesComeFirstInSetupOrder() {
        let facts = HealthFacts(
            microphone: .granted, hasMicrophone: false, hotkey: .listenOnly,
            engine: .failed(message: "gone"), historyError: "read-only")
        #expect(
            HealthReport.issues(for: facts) == [
                .microphoneMissing, .accessibilityLimited, .modelUnavailable(message: "gone"),
                .historyNotSaved(reason: "read-only"),
            ])
        #expect(HealthIssue.accessibilityMissing.isBlocking)
        #expect(HealthIssue.accessibilityLimited.isBlocking)
        #expect(!HealthIssue.modelPreparing(.preparing(progress: nil)).isBlocking)
    }

    @Test func modelIssueTextComesFromTheEngine() {
        #expect(HealthIssue.modelPreparing(.preparing(progress: nil)).title == "Loading speech model…")
        #expect(HealthIssue.modelUnavailable(message: "The download failed.").detail == "The download failed.")
        #expect(HealthIssue.historyNotSaved(reason: "x").detail.hasSuffix("x"))
    }

    @Test func fixesHaveTitles() {
        let fixes: [HealthFix] = [
            .requestMicrophone, .openMicrophoneSettings, .openSoundInputSettings, .requestAccessibility,
            .openAccessibilitySettings, .retryModel,
        ]
        #expect(Set(fixes.map(\.title)).count == fixes.count)
        #expect(fixes.map(\.shortTitle) == ["Allow", "Open", "Open", "Allow", "Open", "Retry"])
    }

    @Test func matchesAFailureToTheIssueBehindIt() {
        let issues: [HealthIssue] = [
            .microphoneMissing, .accessibilityLimited, .modelUnavailable(message: "x"), .historyNotSaved(reason: "y"),
        ]
        #expect(HealthReport.issue(explaining: "No microphone found", in: issues) == .microphoneMissing)
        #expect(HealthReport.issue(explaining: "Accessibility is off", in: issues) == .accessibilityLimited)
        #expect(
            HealthReport.issue(explaining: "Transcription failed: notReady", in: issues)
                == .modelUnavailable(message: "x"))
        #expect(HealthReport.issue(explaining: "Something else", in: issues) == nil)
        #expect(HealthReport.issue(explaining: "No microphone found", in: []) == nil)
    }
}

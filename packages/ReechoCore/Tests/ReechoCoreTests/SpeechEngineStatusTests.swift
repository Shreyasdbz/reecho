// SpeechEngineStatusTests.swift
// The engine status lines shown in the menu.

import Testing

@testable import ReechoCore

@Suite struct SpeechEngineStatusTests {
    @Test func describesEachState() {
        let downloading = ModelInstallProgress(
            phase: .downloading, completedByteCount: 120_400_000, totalByteCount: 483_105_645)
        let verifying = ModelInstallProgress(phase: .verifying, completedByteCount: 1, totalByteCount: 2)
        #expect(
            SpeechEngineStatus.preparing(progress: downloading).description
                == "Downloading speech model: 120 of 483 MB")
        #expect(SpeechEngineStatus.preparing(progress: verifying).description == "Loading speech model…")
        #expect(SpeechEngineStatus.preparing(progress: nil).description == "Loading speech model…")
        #expect(SpeechEngineStatus.ready.description == "Speech model ready")
        #expect(SpeechEngineStatus.failed(message: "broken").description == "broken")
    }

    @Test func turnsErrorsIntoFailures() {
        struct Odd: Error {}
        let storeError = ModelStoreError.downloadFailed(file: "a.bin", reason: "offline")
        #expect(SpeechEngineStatus.failure(storeError) == .failed(message: storeError.message))
        #expect(
            SpeechEngineStatus.failure(CancellationError())
                == .failed(message: "Loading the speech model was cancelled."))
        #expect(SpeechEngineStatus.failure(Odd()).description.hasPrefix("Could not load the speech model: "))
    }

    @Test func describesTranscripts() {
        #expect(SpeechEngineStatus.transcriptDescription("Hello.") == "Transcript: Hello.")
        #expect(SpeechEngineStatus.transcriptDescription("") == "Transcript: (no text)")
    }
}

// EngineHost.swift
// Owns the speech engine for the lifetime of the app: starts loading it at
// launch so it is warm before the first dictation, and publishes its status
// for the menu. Model download is the app's only network access (ADR 0003, 0004).

import Observation
import ReechoCore
import ReechoParakeet

@MainActor
@Observable
final class EngineHost {
    private(set) var status: SpeechEngineStatus = .preparing(progress: nil)
    @ObservationIgnored private var engineStorage: ParakeetEngine?
    @ObservationIgnored private var isLoading = false

    /// The engine, shared by everything that transcribes. It is seen only through the protocol.
    var engine: any SpeechEngine { parakeet }

    private var parakeet: ParakeetEngine {
        if let engineStorage { return engineStorage }
        let engine = ParakeetEngine { [weak self] progress in
            Task { @MainActor in self?.show(progress) }
        }
        engineStorage = engine
        return engine
    }

    /// Verifies, downloads if needed, and loads the model. Safe to call again after a failure.
    func load() {
        guard !isLoading, status != .ready else { return }
        isLoading = true
        status = .preparing(progress: nil)
        let engine = parakeet
        Task {
            do {
                try await engine.prepare()
                status = .ready
            } catch {
                status = .failure(error)
            }
            isLoading = false
        }
    }

    private func show(_ progress: ModelInstallProgress) {
        guard isLoading else { return }
        status = .preparing(progress: progress)
    }
}

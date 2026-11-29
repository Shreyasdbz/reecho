// Keeps the active speech engine available until a replacement has been prepared successfully.

import Foundation
import Observation

/// Two-phase model selection. Preparing another model can fail without interrupting dictation.
@MainActor @Observable
public final class SpeechProfileRuntime {
    /// Model that currently receives recordings.
    public private(set) var active: SpeechProfile
    /// Health of the active engine, independent of a pending replacement.
    public private(set) var status: SpeechEngineStatus = .preparing(progress: nil)
    /// Selection being prepared, if any.
    public private(set) var preparing: SpeechProfile?
    /// Download or verification progress for the pending selection.
    public private(set) var progress: ModelInstallProgress?
    /// True when new weights are ready and a recording is still using the previous engine.
    public private(set) var waitingForIdle = false
    /// Error from the most recent attempt to change profiles.
    public private(set) var switchError: (profile: SpeechProfile, message: String)?
    @ObservationIgnored private var activeEngine: (any SpeechEngine)?
    /// A stable engine shared by the initial warm-up and all on-demand recordings.
    public var engine: any SpeechEngine {
        if let activeEngine { return activeEngine }
        let engine = makeReportingEngine(active)
        activeEngine = engine
        return engine
    }
    /// Supplies a cold engine and forwards its installation progress.
    public typealias Factory = (SpeechProfile, @escaping @Sendable (ModelInstallProgress) -> Void) -> any SpeechEngine
    private let make: Factory
    private let persist: (SpeechProfile) -> Void

    /// Restores a selection without starting a download.
    public init(active: SpeechProfile, make: @escaping Factory, persist: @escaping (SpeechProfile) -> Void) {
        self.active = active
        self.make = make
        self.persist = persist
    }

    /// Prepare the current model on launch or replace it after a user selection. Concurrent requests
    /// are ignored until the pending request finishes; each preparation has one owner.
    public func prepare(_ profile: SpeechProfile, canActivate: @MainActor () -> Bool = { true }) async {
        guard preparing == nil, profile != active || status != .ready else { return }
        preparing = profile
        progress = nil
        switchError = nil
        let replacing = profile != active
        if !replacing { status = .preparing(progress: nil) }
        let prepared = replacing ? makeReportingEngine(profile) : engine
        do {
            try await prepared.prepare()
            // A recording may have started while the download was in progress. Finish that
            // recording with the original model before committing the new choice.
            while replacing && !canActivate() {
                waitingForIdle = true
                try await Task.sleep(for: .milliseconds(100))
            }
            activeEngine = prepared
            active = profile
            status = .ready
            if replacing { persist(profile) }
        } catch {
            let failure = SpeechEngineStatus.failure(error)
            if replacing { switchError = (profile, failure.description) } else { status = failure }
        }
        waitingForIdle = false
        preparing = nil
        progress = nil
    }

    private func makeReportingEngine(_ profile: SpeechProfile) -> any SpeechEngine {
        let meter = ModelProgressMeter()
        return make(profile) { [weak self] update in
            guard meter.shouldPublish(update) else { return }
            Task { @MainActor in
                guard let self, self.preparing == profile else { return }
                self.progress = update
                if profile == self.active { self.status = .preparing(progress: update) }
            }
        }
    }
}

/// A large weight download can deliver tens of thousands of chunks. Send percentage and phase changes
/// to the UI, reserving per-byte accounting for the transport and checksum verifier.
final class ModelProgressMeter: @unchecked Sendable {
    private let lock = NSLock()
    private var phase: ModelInstallProgress.Phase?
    private var percent = -1

    func shouldPublish(_ update: ModelInstallProgress) -> Bool {
        lock.withLock {
            let percent = Int(update.fraction * 100)
            guard percent != self.percent || phase != update.phase else { return false }
            self.percent = percent
            phase = update.phase
            return true
        }
    }
}

// Runs one local summary at a time without making capture or navigation busy.
import Foundation
import Observation
import ReechoCore
import ReechoLlama

@MainActor
@Observable
final class StudioSummaries {
    struct Recording: Equatable, Sendable {
        let id: UUID
        let store: MemoStore
    }

    private struct Job: Sendable {
        let recording: Recording
        let automatic: Bool
        let generator: SummaryGenerator
    }

    let fallback: SummaryModelInstallation
    private let generator: SummaryGenerator
    private var selected: Recording?
    private var pending: [Job] = []
    private var active: Job?
    @ObservationIgnored var onSavedSummaryChange: ((MemoStore) -> Void)?
    @ObservationIgnored private var worker: Task<StudioSummary?, Error>?
    @ObservationIgnored private var reader: Task<Void, Never>?

    private(set) var summary: StudioSummary?
    private(set) var message: String?
    private(set) var insufficientContent = false
    private(set) var loading = false
    private(set) var deleting = false
    private(set) var appleAvailability: SummaryAvailability = .unavailable
    var availability: SummaryAvailability {
        if fallback.state == .installed, fallback.provider.availability == .available { return .available }
        return appleAvailability
    }
    var hasWork: Bool { active != nil || !pending.isEmpty }
    var generating: Bool {
        guard let selected else { return false }
        return active?.recording == selected || pending.contains { $0.recording == selected }
    }

    init() {
        let fallback = SummaryModelInstallation(
            supported: LlamaSummaryRuntime.isSupported, runtime: LlamaSummaryRuntime())
        self.fallback = fallback
        generator = SummaryGenerator(providers: [AppleSummaryProvider(), fallback.provider])
        refreshAvailability()
        Task { await fallback.checkLocalFiles() }
    }

    func refreshAvailability() {
        appleAvailability = AppleSummaryProvider().availability
        fallback.refreshLocalFiles()
    }

    func select(_ recording: Recording?) {
        reader?.cancel()
        if selected != recording {
            summary = nil
            message = nil
            insufficientContent = false
            deleting = false
        }
        selected = recording
        loading = false
        refreshAvailability()
        guard let recording else { return }
        loading = true
        let work = Task.detached(priority: .utility) { try recording.store.summary(recording.id) }
        reader = Task {
            defer { if !Task.isCancelled { loading = false } }
            do {
                let saved = try await work.value
                guard !Task.isCancelled else { return }
                summary = saved
            } catch {
                guard !Task.isCancelled else { return }
                message = "The saved summary couldn’t be opened. \(error.localizedDescription)"
            }
        }
    }

    func enqueue(_ recording: Recording, automatic: Bool) {
        refreshAvailability()
        enqueue(recording, automatic: automatic, using: generator)
    }

    private func enqueue(
        _ recording: Recording, automatic: Bool, using generator: SummaryGenerator
    ) {
        guard generator.availability == .available, active?.recording != recording,
            !pending.contains(where: { $0.recording == recording })
        else { return }
        if selected == recording { message = nil }
        pending.append(Job(recording: recording, automatic: automatic, generator: generator))
        startNext()
    }

    func cancelAutomatic() {
        pending.removeAll(where: \.automatic)
        if active?.automatic == true { worker?.cancel() }
    }

    func delete() {
        guard let selected, let summary, !generating, !loading, !deleting else { return }
        deleting = true
        let work = Task.detached(priority: .utility) { try selected.store.deleteSummary(summary, for: selected.id) }
        Task {
            defer { if self.selected == selected { deleting = false } }
            do {
                try await work.value
                onSavedSummaryChange?(selected.store)
                guard self.selected == selected else { return }
                reader?.cancel()
                loading = false
                self.summary = nil
                message = nil
            } catch {
                guard self.selected == selected else { return }
                message = "The summary couldn’t be deleted. \(error.localizedDescription)"
            }
        }
    }

    private func startNext() {
        guard active == nil, !pending.isEmpty else { return }
        let job = pending.removeFirst()
        active = job
        let work = Task.detached(priority: .utility) {
            try await job.recording.store.generateSummary(
                for: job.recording.id, using: job.generator, replacingExisting: !job.automatic)
        }
        worker = work
        Task {
            defer {
                active = nil
                worker = nil
                refreshAvailability()
                startNext()
            }
            do {
                let saved = try await work.value
                if saved != nil { onSavedSummaryChange?(job.recording.store) }
                guard selected == job.recording else { return }
                reader?.cancel()
                loading = false
                summary = saved
            } catch is CancellationError {
            } catch SummaryError.insufficientContent {
                guard selected == job.recording else { return }
                insufficientContent = true
                message = SummaryError.insufficientContent.localizedDescription
            } catch {
                guard selected == job.recording else { return }
                message =
                    "Couldn’t generate a summary. \(error is SummaryError ? error.localizedDescription : "Try again.")"
            }
        }
    }

    #if DEBUG
        func generateFixture(for recording: Recording) {
            enqueue(
                recording, automatic: false,
                using: SummaryGenerator(providers: [FixtureSummaryProvider()]))
        }

        private struct FixtureSummaryProvider: SummaryProvider {
            let id = "debug.fixture"
            let availability = SummaryAvailability.available

            func summarize(_ request: SummaryRequest) async throws -> String {
                try await Task.sleep(for: .seconds(3))
                return request.meeting
                    ? "The group discussed the recording topic. They considered what to do next."
                    : "The speaker outlined the topic. The recording describes what they plan to do."
            }
        }
    #endif
}

// Pipeline.swift
// Runs stages in order, measures each one, and applies the skip and fallback
// rules declared on each slot.

/// What happened to a stage during a run.
public enum StageOutcome: Sendable, Equatable {
    case completed
    case skipped
    /// An optional stage failed; its input was passed on unchanged.
    case fellBack(reason: String)
}

/// Timing and outcome of one stage in a run.
public struct StageReport: Sendable, Equatable {
    public let stageID: String
    public let outcome: StageOutcome
    public let duration: Duration

    public init(stageID: String, outcome: StageOutcome, duration: Duration) {
        self.stageID = stageID
        self.outcome = outcome
        self.duration = duration
    }
}

/// The result of a full pipeline run.
public struct PipelineResult: Sendable {
    public let payload: PipelinePayload
    public let reports: [StageReport]

    /// Sum of all stage durations.
    public var totalDuration: Duration {
        reports.reduce(.zero) { $0 + $1.duration }
    }
}

/// A required stage failed, so the run produced no result.
public struct PipelineError: Error, Sendable {
    public let stageID: String
    public let underlying: any Error
    /// Reports for the stages that ran before the failure.
    public let reports: [StageReport]
}

/// Errors raised when a pipeline is built incorrectly.
public enum PipelineConfigurationError: Error, Equatable {
    case duplicateStageID(String)
}

/// An ordered list of stages.
public struct Pipeline: Sendable {
    public private(set) var slots: [StageSlot]

    /// - Throws: `PipelineConfigurationError.duplicateStageID` when two stages share an identifier.
    public init(_ slots: [StageSlot]) throws {
        var seen = Set<String>()
        for slot in slots where !seen.insert(slot.stage.id).inserted {
            throw PipelineConfigurationError.duplicateStageID(slot.stage.id)
        }
        self.slots = slots
    }

    /// Enables or disables the stage with the given identifier.
    /// - Returns: `false` when no such stage exists.
    @discardableResult
    public mutating func setEnabled(_ enabled: Bool, stageID: String) -> Bool {
        guard let index = slots.firstIndex(where: { $0.stage.id == stageID }) else { return false }
        slots[index].isEnabled = enabled
        return true
    }

    /// Runs every enabled stage in order.
    /// - Throws: `PipelineError` when a required stage fails, `CancellationError` when the task is cancelled.
    public func run(_ input: PipelinePayload, clock: some Clock<Duration> = ContinuousClock()) async throws
        -> PipelineResult
    {
        var payload = input
        var reports: [StageReport] = []
        for slot in slots {
            try Task.checkCancellation()
            let id = slot.stage.id
            guard slot.isEnabled else {
                reports.append(StageReport(stageID: id, outcome: .skipped, duration: .zero))
                continue
            }
            let start = clock.now
            do {
                payload = try await slot.stage.process(payload)
                reports.append(
                    StageReport(stageID: id, outcome: .completed, duration: start.duration(to: clock.now)))
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                let elapsed = start.duration(to: clock.now)
                guard slot.isOptional else {
                    throw PipelineError(stageID: id, underlying: error, reports: reports)
                }
                reports.append(
                    StageReport(stageID: id, outcome: .fellBack(reason: "\(error)"), duration: elapsed))
            }
        }
        return PipelineResult(payload: payload, reports: reports)
    }
}

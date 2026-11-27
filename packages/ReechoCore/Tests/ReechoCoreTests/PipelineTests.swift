import Testing

@testable import ReechoCore

private struct AppendStage: Stage {
    let id: String
    func process(_ payload: PipelinePayload) async throws -> PipelinePayload {
        var payload = payload
        payload.text += id
        return payload
    }
}

private struct Boom: Error {}

private struct FailingStage: Stage {
    let id: String
    func process(_ payload: PipelinePayload) async throws -> PipelinePayload { throw Boom() }
}

@Suite struct PipelineTests {
    @Test func runsStagesInOrderAndReportsEach() async throws {
        let pipeline = try Pipeline([StageSlot(AppendStage(id: "a")), StageSlot(AppendStage(id: "b"))])
        let result = try await pipeline.run(PipelinePayload())
        #expect(result.payload.text == "ab")
        #expect(result.reports.map(\.stageID) == ["a", "b"])
        #expect(result.reports.allSatisfy { $0.outcome == .completed })
        #expect(result.totalDuration >= .zero)
    }

    @Test func skipsDisabledStages() async throws {
        var pipeline = try Pipeline([StageSlot(AppendStage(id: "a")), StageSlot(AppendStage(id: "b"))])
        let found = pipeline.setEnabled(false, stageID: "a")
        let missing = pipeline.setEnabled(false, stageID: "missing")
        #expect(found)
        #expect(!missing)
        let result = try await pipeline.run(PipelinePayload())
        #expect(result.payload.text == "b")
        #expect(result.reports.first?.outcome == .skipped)
    }

    @Test func optionalStageFailureFallsBackToItsInput() async throws {
        let pipeline = try Pipeline([
            StageSlot(AppendStage(id: "a")),
            StageSlot(FailingStage(id: "cleanup"), isOptional: true),
            StageSlot(AppendStage(id: "c")),
        ])
        let result = try await pipeline.run(PipelinePayload())
        #expect(result.payload.text == "ac")
        guard case .fellBack = result.reports[1].outcome else {
            Issue.record("expected fallback, got \(result.reports[1].outcome)")
            return
        }
    }

    @Test func requiredStageFailureAbortsWithPartialReports() async throws {
        let pipeline = try Pipeline([StageSlot(AppendStage(id: "a")), StageSlot(FailingStage(id: "engine"))])
        let error = await #expect(throws: PipelineError.self) {
            try await pipeline.run(PipelinePayload())
        }
        #expect(error?.stageID == "engine")
        #expect(error?.underlying is Boom)
        #expect(error?.reports.map(\.stageID) == ["a"])
    }

    @Test func rejectsDuplicateStageIDs() {
        #expect(throws: PipelineConfigurationError.duplicateStageID("a")) {
            try Pipeline([StageSlot(AppendStage(id: "a")), StageSlot(AppendStage(id: "a"))])
        }
    }

    @Test func cancelledTaskStopsTheRun() async throws {
        let pipeline = try Pipeline([StageSlot(AppendStage(id: "a"))])
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await pipeline.run(PipelinePayload())
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
